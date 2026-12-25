# frozen_string_literal: true

module Registrations
  # Takes a drop back. A player removed from the waiting list returns to the place they had in it (never into the
  # event ahead of the others waiting, nor into a tournament under way); a place free meanwhile goes to the first in
  # line. A player who was in the event comes back playing.
  class UndoDrop
    def self.call(participant:)
      event = participant.event
      event.with_lock(Round::STEP_LOCK) do # as Drop
        next unless participant.reload.dropped?

        participant.update!(dropped: false, drop_reason: nil, left_waitlist: false,
                            waitlisted: participant.left_waitlist)
        next unless participant.waitlisted?

        event.return_to_waitlist!(participant)
        event.fill_from_waitlist!
      end
      participant.reload
    end
  end
end
