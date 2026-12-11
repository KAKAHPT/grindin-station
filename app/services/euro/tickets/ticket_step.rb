# frozen_string_literal: true

module Euro
  module Tickets
    # One thing the Final TO does to a player's ticket (approve, send back, paid, undo paid): the lock, the
    # check, the audit. A step the rules say no to raises Euro::Refused and changes nothing.
    class TicketStep
      REASON = false

      def self.call(by:, ticket:, note: nil)
        new(by, ticket, note).call
      end

      def initialize(by, ticket, note)
        @by = by
        @ticket = ticket
        @note = note
      end

      def call
        Championship.current.with_lock do
          ActiveRecord::Base.transaction(requires_new: true) do
            step
          end
        end
        ticket
      end

      private

      attr_reader :by, :ticket

      def step
        ticket.reload
        raise Refused, :not_allowed unless by.final? && allowed?

        @note = Message.note!(@note, required: self.class::REASON)
        apply
        Chain.audit_ticket(self.class::KIND, by, ticket)
      end

      def entry = ticket.euro_event

      # The TO who organized the event and, for a regional TO's event, the country TO above.
      def organizers
        own = Role.where(id: entry.role_id)
        own.or(Role.where(id: own.select(:parent_id))).pluck(:user_id)
      end

      # The money of a ticket is not touched while a request to replace or release it is on its way.
      def not_frozen!
        raise Refused, :change_open if ticket.frozen_by_change?
      end
    end
  end
end
