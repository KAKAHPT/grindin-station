# frozen_string_literal: true

module Registrations
  # Drops a participant (reason "drop", "no_show" or "disqualified"). Before the swiss starts the first on the
  # waitlist takes the freed place. An unpublished round is rebuilt (EventParticipant#rebuild_round);
  # after publication the player keeps the seat and is left out of the next pairing.
  # `by` is the audited actor.
  class Drop
    def self.call(participant:, by:, reason: "drop") # rubocop:disable Metrics/MethodLength
      event = participant.event
      event.with_lock(Round::STEP_LOCK) do # as whoever holds the event already took it (Leagues::Leave)
        # Read again under the lock: a second Drop of the same player (two tabs, the player and the desk) does nothing.
        return participant if participant.reload.dropped?

        participant.update!(dropped: true, dropped_at: Time.current, drop_reason: reason,
                            left_waitlist: participant.waitlisted?,
                            waitlisted: false, waitlist_position: nil)
        event.fill_from_waitlist!
      end
      Audit.record(:participant_dropped, actor: by, subject: participant, event: event,
                                         participant_id: participant.id, reason: reason)
      participant
    end
  end
end
