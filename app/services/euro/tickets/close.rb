# frozen_string_literal: true

module Euro
  module Tickets
    # The TO of a finished event closes its tickets: the ones not given return to their share (or, for a country
    # TO, to the country's free tickets).
    class Close
      def self.call(by:, euro_event:)
        Championship.current.with_lock do
          given = left_over!(by, euro_event.reload)
          euro_event.update!(tickets: given)
          Audit.record("euro_tickets_closed", actor: by.user, subject: euro_event, event: euro_event.event,
                                              tickets: given)
        end
        euro_event
      end

      # How many tickets the event has given, once it is sure some are left to close.
      def self.left_over!(by, entry)
        raise Refused, :not_allowed unless entry.accepted? && Chain.acts_for?(by, entry)
        raise Refused, :not_finished unless entry.tournament_gone? || entry.event.finished?

        given = entry.tickets_given
        raise Refused, :nothing_to_close if given >= entry.tickets

        given
      end
      private_class_method :left_over!
    end
  end
end
