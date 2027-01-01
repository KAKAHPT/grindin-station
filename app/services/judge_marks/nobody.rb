# frozen_string_literal: true

module JudgeMarks
  # Nobody is at a table whose result is missing: it is said once, so no other judge walks there, and the table's
  # players are asked for the result.
  class Nobody
    KIND = "table_result_missing"
    # Undone and pressed again within this time, the players are not told a second time.
    AGAIN = 5.minutes

    def self.call(event:, pod:, judge:)
      JudgeMarks.at_table(event, pod.id) do |table|
        raise Refused, :not_started unless table.round.started?

        mark = event.judge_marks.open.find_by(pod: table, kind: "nobody")
        next said_before(mark, judge) if mark

        tell(table)
        event.judge_marks.create!(pod: table, user: judge, kind: "nobody").tap do |new_mark|
          Audit.record("judge_mark_added", actor: judge, subject: new_mark, event: event, kind: "nobody",
                                           pod_id: table.id)
        end
      end
    end

    # When the players of these tables were last told, by table; a table of guests has nobody to tell.
    def self.told(pod_ids)
      Notification.where(kind: KIND, subject_type: "Pod", subject_id: pod_ids).group(:subject_id).maximum(:created_at)
    end

    # The same judge pressing twice has what they asked for.
    def self.said_before(mark, judge)
      return mark if mark.user_id == judge.id

      raise Refused.new(:taken, name: mark.user&.display_name)
    end

    def self.tell(table)
      last = told(table.id)[table.id]
      Notify.participants(table, kind: KIND, subject: table) if last.nil? || last <= AGAIN.ago
    end
    private_class_method :said_before, :tell
  end
end
