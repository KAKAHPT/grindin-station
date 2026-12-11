# frozen_string_literal: true

module Euro
  module Tickets
    # The Final TO takes a "paid" back (a mistake); the same people are told.
    class UndoPaid < TicketStep
      KIND = "unpaid"

      private

      def allowed? = ticket.approved? && ticket.paid?

      def apply
        not_frozen!
        ticket.update!(paid_at: nil, paid_by: nil)
        Notify.create_for(organizers, kind: "euro_ticket_unpaid", subject: ticket)
      end
    end
  end
end
