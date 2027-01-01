# frozen_string_literal: true

module JudgeMarks
  # A judge goes to a table: the watch they had elsewhere ends. At the same table again only the reason changes.
  class Watch
    def self.call(event:, pod:, judge:, reason: nil)
      JudgeMarks.at_table(event, pod.id) do |table|
        # The same judge at another table in the same instant: one after the other, so the earlier watch is ended.
        User.lock(Round::STEP_LOCK).find(judge.id)
        JudgeMark.leave_for(table.id, event_id: event.id, user_id: judge.id)
        come(event.judge_marks.open.find_or_initialize_by(pod: table, user: judge, kind: "watching"), reason)
      end
    end

    def self.come(mark, reason)
      mark.update!(reason: reason)
      Audit.record("judge_mark_added", actor: mark.user, subject: mark, event: mark.event, kind: mark.kind,
                                       reason: reason, pod_id: mark.pod_id)
      mark
    end
    private_class_method :come
  end
end
