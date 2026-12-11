# frozen_string_literal: true

module Euro
  module Tickets
    # The Final TO marks an approved ticket paid; the organizing TO and, for a regional TO's event, the country
    # TO are told.
    class MarkPaid < TicketStep
      KIND = "paid"

      private

      def allowed? = ticket.approved? && !ticket.paid?

      def apply
        not_frozen!
        ticket.update!(paid_at: Time.current, paid_by: by.user)
        Notify.create_for(organizers, kind: "euro_ticket_paid", subject: ticket)
      end
    end
  end
end
