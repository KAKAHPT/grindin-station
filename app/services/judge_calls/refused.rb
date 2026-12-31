# frozen_string_literal: true

module JudgeCalls
  # A step on a call that was not taken, with the reason: passed (it is with the head judge, by name), over, waiting
  # (nobody took it yet), taken (whom it would go to has it, by name), yourself, or ruling (missing or too long).
  class Refused < StandardError
    attr_reader :reason, :name

    def initialize(reason, name: nil)
      @reason = reason
      @name = name
      super(reason.to_s)
    end
  end
end
