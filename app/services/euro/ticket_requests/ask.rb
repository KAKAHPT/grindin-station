# frozen_string_literal: true

module Euro
  module TicketRequests
    # The TO of an accepted event asks for more tickets for it, with a reason: a regional TO asks their country
    # TO, a country TO the Final TO. One request per event at a time.
    class Ask
      def self.call(by:, euro_event:, amount:, note:)
        new(by, euro_event).call(amount, note)
      rescue ActiveRecord::RecordNotUnique
        raise Refused, :already_asked
      end

      def initialize(by, entry)
        @by = by
        @entry = entry
      end

      def call(amount, note)
        Championship.current.with_lock do
          @entry.reload
          check
          create(Tickets::Amount.read(amount, least: 1), Message.note!(note, required: true))
        end
      end

      private

      def check
        raise Refused, :not_allowed unless @entry.accepted? && @by.role.present? && @by.role.id == @entry.role_id
        raise Refused, :tournament_gone if @entry.tournament_gone?
        raise Refused, :asking_off unless Permissions.on?(:tos_ask_tickets)
        raise Refused, :already_asked if @entry.ticket_requests.open.exists?
      end

      def create(amount, note)
        role = @by.role
        request = TicketRequest.create!(euro_event: @entry, role: role, amount_asked: amount, amount: amount,
                                        state: role.regional_to? ? "with_country" : "with_final",
                                        state_since: Time.current)
        Message.write!(subject: request, by: @by, kind: "asked", body: note)
        Audit.record("euro_tickets_asked", actor: @by.user, subject: request, event: @entry.event, amount: amount)
        Notify.create_for(Chain.holders(request), kind: "euro_tickets_asked", subject: request)
        request
      end
    end
  end
end
