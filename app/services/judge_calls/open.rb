# frozen_string_literal: true

module JudgeCalls
  # Opens a judge call and tells the event's organizers and judges (but those who turned that bell off in the
  # Judge Center, and whoever opened it from there). A pod has one open call at most (a unique index): when the
  # pod already has one, the new reason is added to it and the staff are told again. The savepoint keeps a caller's
  # transaction usable after the refused insert.
  class Open
    # kind: what the staff's notice says; a contested result is "table_contested" (owner, 2026-12-10).
    # reason: what a person typed; detail: what the site says about the table, as data (JudgeCallsHelper).
    def self.call(event:, reason: nil, detail: nil, pod: nil, participant: nil, except: [], kind: "judge_call") # rubocop:disable Metrics/ParameterLists -- keywords, each with its default
      JudgeCall.transaction do
        # The table first, as a report or a contest does: the other way round the two could block each other.
        Pod.lock.where(id: pod.id).pick(:id) if pod
        call = create_or_add(event: event, reason: reason, detail: detail, pod: pod, participant: participant)
        Notify.staff(event, kind: kind, subject: call, except: event.judge_call_mutes.pluck(:user_id) + except)
        call
      end
    end

    def self.create_or_add(event:, reason:, detail:, pod:, participant:)
      JudgeCall.transaction(requires_new: true) do
        JudgeCall.create!(event: event, pod: pod, participant: participant, reason: limit(reason),
                          details: [detail].compact)
      end
    rescue ActiveRecord::RecordNotUnique
      open = JudgeCall.find_by!(pod: pod, status: "open")
      open.update!(reason: limit([open.reason, reason].compact_blank.join("\n")),
                   details: open.details + [detail].compact)
      ExpireJob.schedule(open.id) # what was added has five minutes of its own
      open
    end

    def self.limit(reason)
      reason.to_s.truncate(JudgeCall::REASON_MAX_LENGTH).presence
    end
    private_class_method :create_or_add, :limit
  end
end
