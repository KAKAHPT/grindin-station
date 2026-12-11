# frozen_string_literal: true

module Euro
  # A step of the championship that the rules say no to. `reason` names the rule (its sentence is
  # `euro.refused.<reason>`); `number` is the figure that blocks it, when there is one.
  class Refused < StandardError
    attr_reader :reason, :number

    def initialize(reason, number = nil)
      @reason = reason
      @number = number
      super(reason.to_s)
    end

    def message_for_people = I18n.t("euro.refused.#{reason}", count: number, default: reason.to_s.humanize)
  end
end
