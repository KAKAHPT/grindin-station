# frozen_string_literal: true

# What the judges say about the tables being played (JudgeMark). Every step holds the table and reads it again, so two
# people at once come one after the other, and the other Judge Centers of the event follow.
module JudgeMarks
  # Not taken, with the reason: over (the table is not being played any more), not_started (its round has not begun),
  # gone (its round was undone), ended (the mark had been taken away), not_yours, or taken (somebody else said it, by
  # name).
  class Refused < StandardError
    attr_reader :reason, :name

    def initialize(reason, name: nil)
      @reason = reason
      @name = name
      super(reason.to_s)
    end
  end

  extend self

  # The event comes before its table, as for whoever contests a result: a mark needs both rows.
  def at_table(event, pod_id)
    JudgeMark.transaction do
      event = Event.lock("FOR KEY SHARE").find(event.id)
      table = Pod.lock.find_by(id: pod_id) || raise(Refused, :gone)
      raise Refused, :over unless played?(event, table)

      yield(table).tap { refresh(event) }
    end
  end

  # Ends a mark (Leave, Undo).
  def finish(mark, by:)
    at_table(mark.event, mark.pod_id) do
      raise Refused, :ended unless JudgeMark.open.exists?(mark.id)

      mark.update!(ended_at: Time.current)
      Audit.record("judge_mark_ended", actor: by, subject: mark, event: mark.event, kind: mark.kind,
                                       pod_id: mark.pod_id)
      mark
    end
  end

  private

  def played?(event, table)
    !event.canceled? && table.round.published? && !table.round.past? && !table.finished? &&
      !JudgeCalls::Desk.new(event).left_behind?(table)
  end

  # Whoever pressed gets the page with the answer.
  def refresh(event)
    request = Turbo.current_request_id
    ActiveRecord.after_all_transactions_commit { LiveBroadcasts.refresh_judge_tools(event.id, request_id: request) }
  end
end
