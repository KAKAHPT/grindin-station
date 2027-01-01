# frozen_string_literal: true

module JudgeCalls
  # The judge who passed a call on (AskHead) takes the request back, to settle the call or to ask again.
  class TakeBack
    def self.call(call:, by:)
      return unless call.take_back!(by: by)

      Audit.record("judge_call_taken_back", actor: by, subject: call, event: call.event)
    end
  end
end
