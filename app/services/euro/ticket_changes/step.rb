# frozen_string_literal: true

module Euro
  module TicketChanges
    # A step of a request to replace or release a qualified player's ticket.
    class Step < RequestStep
      AUDIT = "euro_change"

      private

      def ticket = request.ticket
      # The standings of a finished tournament are enough: nothing here needs it to be still running.
      def needs_tournament? = false
      def audit_data = { kind: request.kind }
    end
  end
end
