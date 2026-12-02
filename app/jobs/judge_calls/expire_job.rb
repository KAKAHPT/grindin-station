# frozen_string_literal: true

module JudgeCalls
  # Five minutes after a call opens: when no judge took it, it leaves the queue as "unanswered".
  class ExpireJob < ApplicationJob
    # Adapters that cannot delay (the inline one in development) skip it: the Judge Center expires stale calls
    # itself each time it is opened.
    def self.schedule(call_id)
      set(wait: JudgeCall::ANSWER_WINDOW).perform_later(call_id)
    rescue NotImplementedError
      nil
    end

    def perform(call_id)
      JudgeCall.find_by(id: call_id)&.expire!
    end
  end
end
