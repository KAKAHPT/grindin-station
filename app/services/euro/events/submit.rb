# frozen_string_literal: true

module Euro
  module Events
    # A TO asks one of their own tournaments into the circuit: a regional TO's request goes to their country TO, a
    # country TO's to the Final TO. With `on_behalf_of` the Final TO adds a tournament for a TO (the way in while
    # the TOs' own switch is off): accepted at once, out of that TO's tickets.
    class Submit
      def self.call(by:, event:, tickets:, note: nil, on_behalf_of: nil)
        new(by, event, on_behalf_of).call(Tickets::Amount.read(tickets, least: 1), note)
      rescue ActiveRecord::RecordNotUnique
        raise Refused, :already_submitted
      end

      def initialize(by, event, on_behalf_of)
        @by = by
        @event = event
        @for = on_behalf_of
        @role = on_behalf_of || by.role
      end

      def call(tickets, note)
        check
        note = Message.note!(note, required: false)
        Championship.current.with_lock do
          raise Refused, :already_submitted if Event.live.exists?(event: @event)

          Chain.fit!(@role, tickets) if @for
          create(tickets, note)
        end
      end

      private

      def check
        raise Refused, :not_allowed unless @for ? for_a_to? : own_role?
        raise Refused, :switched_off unless @for || @by.site_admin? || Permissions.on?(:tos_submit_events)
        raise Refused, :not_your_tournament unless Chain.submittable?(@event, @role)
      end

      def for_a_to? = @by.final? && @for.active? && !@for.final_to?
      def own_role? = @role.present? && !@role.final_to?

      def state
        return "accepted" if @for

        @role.regional_to? ? "with_country" : "with_final"
      end

      def create(tickets, note)
        entry = Event.create!(event: @event, role: @role, country: @role.country, tickets_asked: tickets,
                              tickets: tickets, state: state, state_since: Time.current,
                              decided_by: (@by.user if @for))
        record(entry, note)
        entry
      end

      def record(entry, note)
        Message.write!(subject: entry, by: @by, kind: @for ? "added" : "submitted", body: note)
        Audit.record("euro_event_#{@for ? 'added' : 'submitted'}", actor: @by.user, subject: entry, event: @event,
                                                                    state: entry.state, tickets: entry.tickets)
        people = @for ? [@role.user_id] : Chain.holders(entry)
        Notify.create_for(people, kind: @for ? "euro_event_accepted" : "euro_event_waiting", subject: entry)
      end
    end
  end
end
