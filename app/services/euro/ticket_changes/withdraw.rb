# frozen_string_literal: true

module Euro
  module TicketChanges
    # The TO who asked takes the request back while it waits.
    class Withdraw < Step
      FROM = Climbing::OPEN
      KIND = "withdrawn"

      private

      def allowed? = asker?
      def apply = move("withdrawn")
    end
  end
end
