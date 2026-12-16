# frozen_string_literal: true

module Road
  # The tickets of a Road to Euro qualifier: when their holders can be picked and who can hold one.
  module Tickets
    # A save the rules refuse: :twice, :not_in_event, :too_many or :not_open.
    class Refused < StandardError
      attr_reader :reason

      def initialize(reason)
        @reason = reason
        super(reason.to_s)
      end
    end

    extend self

    # The holders are picked once the tournament is over: finished on the site, or (run elsewhere, abandoned,
    # forgotten) its last day already past. Only while it is listed on the Road (not a draft, canceled or taken off).
    def open?(event)
      return false unless event.road_listed?

      event.state.to_s == "finished" || (event.road_last_day.present? && event.road_last_day < Date.current)
    end

    # Who may hold a ticket: the registered players (never the waiting list, never one who withdrew without a final
    # place), those with a final place first in place order, then the others by name.
    def choices(event)
      entries = event.event_participants.where(waitlisted: false)
        .where("event_participants.dropped = false OR event_participants.final_position IS NOT NULL")
        .includes(player: :user).to_a
      placed, rest = entries.partition(&:final_position)
      placed.sort_by(&:final_position) + rest.sort_by { |entry| entry.player.name.to_s.downcase }
    end
  end
end
