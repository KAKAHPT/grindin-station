# frozen_string_literal: true

module SavedEvents
  # After a registration counts (new, or out of the waiting list): when the event's player limit leaves 1 to
  # SavedEvents::Notify::FEW_SEATS places, tell the players who saved it (once each).
  class FewSeatsJob < ApplicationJob
    queue_as :default

    def perform(event)
      return unless event.accepts_registrations? && event.maximum_participants.finite?

      left = event.maximum_participants - event.playing_participants_count
      Notify.call(event, "saved_few_seats") if left.between?(1, Notify::FEW_SEATS)
    end
  end
end
