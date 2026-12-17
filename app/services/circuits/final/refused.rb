# frozen_string_literal: true

module Circuits
  module Final
    # A final action that cannot be done: no_final, not_ready (circuit events still to finish), final_not_open (the
    # final is not open for registration), registered (the player is already in the final).
    class Refused < StandardError
      attr_reader :reason

      def initialize(reason)
        @reason = reason
        super(reason.to_s)
      end
    end
  end
end
