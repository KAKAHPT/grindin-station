# frozen_string_literal: true

module Euro
  module Tickets
    # After acceptance an event's tickets go down only by the Final TO, never below the ones already given.
    # (They go up only through a more-tickets request.)
    class Lower
      def self.call(by:, euro_event:, tickets:)
        Championship.current.with_lock do
          euro_event.reload
          raise Refused, :not_allowed unless by.final? && euro_event.accepted?

          lower(by, euro_event, Amount.read(tickets))
        end
        euro_event
      end

      def self.lower(by, entry, tickets)
        raise Refused, :only_lower if tickets >= entry.tickets

        given = entry.tickets_given
        raise Refused.new(:below_given, given) if tickets < given

        entry.update!(tickets: tickets)
        Audit.record("euro_event_lowered", actor: by.user, subject: entry, event: entry.event, tickets: tickets)
        Notify.create_for([entry.role.user_id], kind: "euro_event_lowered", subject: entry)
      end
      private_class_method :lower
    end
  end
end
