# frozen_string_literal: true

module Euro
  module TicketChanges
    # A qualified player cannot go. The TO who organized the tournament asks, with a reason, to replace them with
    # another player of its final standings, or to release the ticket. A regional TO's request goes to their
    # country TO, a country TO's to the Final TO. One request per ticket at a time.
    class Ask
      def self.call(by:, ticket:, kind:, note:, participant_id: nil)
        new(by, ticket).call(kind.to_s, participant_id, note)
      rescue ActiveRecord::RecordNotUnique
        raise Refused, :already_asked
      end

      def initialize(by, ticket)
        @by = by
        @ticket = ticket
      end

      def call(kind, participant_id, note)
        Championship.current.with_lock do
          check(kind)
          note = Message.note!(note, required: true)
          replacement = Chain.replacement!(@ticket, participant_id) if kind == "replace"
          raise Refused, :already_asked if @ticket.changes_asked.open.exists?

          create(kind, replacement, note)
        end
      end

      private

      def check(kind)
        @ticket.reload
        raise Refused, :not_allowed unless @ticket.approved? && Chain.acts_for?(@by, @ticket.euro_event)
        raise Refused, :bad_kind unless TicketChange::KINDS.include?(kind)
      end

      # A regional TO's own request goes to their country TO; every other one straight to the Final TO.
      def first_state(role)
        Chain.own?(@by, @ticket.euro_event) && role.regional_to? ? "with_country" : "with_final"
      end

      def create(kind, replacement, note)
        role = @by.role || @ticket.euro_event.role
        change = TicketChange.create!(ticket: @ticket, role: role, kind: kind, new_participant: replacement,
                                      state: first_state(role), state_since: Time.current)
        Message.write!(subject: change, by: @by, kind: "asked", body: note)
        Audit.record("euro_change_asked", actor: @by.user, subject: change, event: @ticket.event, kind: kind)
        Notify.create_for(Chain.holders(change), kind: "euro_change_waiting", subject: change)
        change
      end
    end
  end
end
