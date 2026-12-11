# frozen_string_literal: true

module Euro
  module TicketRequests
    # A step of a more-tickets request.
    class Step < RequestStep
      AUDIT = "euro_tickets"

      private

      def audit_data = { amount: request.amount }
    end
  end
end
