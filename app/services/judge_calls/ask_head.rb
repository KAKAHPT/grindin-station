# frozen_string_literal: true

module JudgeCalls
  # The judge at a call passes it to the event's head judge, or to its owner when there is none, with what they ruled.
  # That one person is told, also when they turned the event's judge calls off.
  class AskHead
    KIND = "head_judge_asked"

    # Whoever has the call now.
    def self.call(call:, by:, ruling:, appeal: false)
      ruling = ruling.to_s.squish
      raise Refused, :ruling unless ruling.size.between?(1, JudgeCall::RULING_MAX_LENGTH)

      pass_on(call, by, ruling, appeal)
      call.acknowledged_by
    end

    def self.pass_on(call, by, ruling, appeal)
      desk = Desk.new(call.event)
      raise Refused, :yourself if desk.head.nil?

      JudgeCall.transaction do
        next unless call.ask!(to: desk.head, of: desk.head_kind, by: by, ruling: ruling, appeal: appeal)

        Notify.create_for([desk.head.id], kind: KIND, subject: call)
        ActiveRecord.after_all_transactions_commit { audit(call, by) }
      end
    end

    def self.audit(call, by)
      Audit.record("judge_call_asked_head", actor: by, subject: call, event: call.event,
                                            to: call.acknowledged_by_user_id, appeal: call.appeal)
    end
    private_class_method :pass_on, :audit
  end
end
