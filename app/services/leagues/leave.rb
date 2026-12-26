# frozen_string_literal: true

module Leagues
  # A player leaves the league, by themselves or dropped by the organizer. Refused while they sit at a full
  # table still to finish (it must be reported or cancelled first), and while the top cut is played. A table they
  # opened and still waits is closed, and their seat at someone else's is freed. Before the league starts the
  # registration is removed and the waitlist moves up; afterwards it is a drop: the games played stay in the
  # standings. A drop too while suspended: the entry keeps the suspension, and coming back is the organizer's Readmit.
  class Leave
    # The states with nothing played yet. Any other one keeps the entry, a canceled league too: it may come back.
    BEFORE_THE_START = %w[draft registration_open registration_closed].freeze

    def self.call(league:, participant:, by:, reason: "drop") # rubocop:disable Metrics/MethodLength
      League.transaction do
        league.lock!(Round::STEP_LOCK) # first, as Tables::Join
        # A player who left after winning their table was in no later round, and Readmit is over by then.
        raise Tables::NotAllowed, "cut_playing" if league.finals?

        participant.lock!
        free_seat(participant)
        if league.state.in?(BEFORE_THE_START) && !participant.suspended?
          remove(league, participant)
        else
          Registrations::Drop.call(participant: participant, by: by, reason: reason)
        end
      end
    end

    def self.free_seat(participant) # rubocop:disable Metrics/MethodLength
      seat = LeagueTableSeat.active.find_by(event_participant_id: participant.id) or return
      table = seat.league_table
      # Seen before its row is asked for: whoever settles it holds it and waits for the league.
      raise Tables::NotAllowed, "finish_first" if table.filled?

      table.lock!

      if table.opener_id == participant.id
        table.release_seats!
        table.update!(state: "closed")
      else
        seat.destroy!
        table.touch # rubocop:disable Rails/SkipsModelValidations -- pushes the list to the page
      end
    end

    def self.remove(league, participant)
      league.with_lock(Round::STEP_LOCK) do
        participant.destroy!
        league.fill_from_waitlist!
      end
    end
    private_class_method :free_seat, :remove
  end
end
