# frozen_string_literal: true

module Euro
  module Tickets
    # The Final TO sends a given ticket back with a reason: it no longer counts, so the organizer may give it
    # again, to that player or another.
    class SendBack < TicketStep
      KIND = "sent_back"
      REASON = true

      private

      def allowed? = ticket.given?

      def apply
        ticket.update!(state: "sent_back")
        Message.write!(subject: ticket, by: by, kind: KIND, body: @note)
        Notify.create_for([entry.role.user_id], kind: "euro_ticket_sent_back", subject: ticket)
      end
    end
  end
end
