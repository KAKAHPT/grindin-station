# frozen_string_literal: true

module Tournaments
  # A finished tournament goes back to its last round so a result can be corrected; closing it again finishes.
  module Reopen
    extend self

    def allowed?(tournament) = tournament.is_a?(Tournament) && tournament.finished? && tournament.rounds.any?

    def call(tournament, by: nil)
      last = tournament.rounds.max_by(&:number)
      state = last.is_a?(SingleEliminationRound) ? "single_elimination" : "swiss"
      Tournament.transaction do
        undo_early_finish(tournament) if early?(tournament, last)
        back_to(tournament, state, last)
      end
      Audit.record(:event_state_changed, actor: by, subject: tournament, event: tournament, from: "finished", to: state)
      Rankings::RebuildJob.schedule!
      # A reopened event is not finished: its points leave the circuit until it finishes again.
      Circuits::UpdateStandingsJob.perform_now(tournament.circuit) if tournament.circuit
      last
    end

    def back_to(tournament, state, last)
      # Finished allows no transition back: the one step the undo of a round also takes, with no state side effects.
      tournament.update_columns(state: Tournament.states[state], updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      tournament.event_participants.update_all(final_position: nil) # rubocop:disable Rails/SkipsModelValidations
      last.update!(finished_at: nil)
      ::Standings::Snapshot.discard(tournament, last.number) if last.is_a?(SwissRound)
    end

    # Finished before its real end: rounds or the cut still to play.
    def early?(tournament, last)
      return !last.last_single_elimination_round? unless last.is_a?(SwissRound)

      !last.last_swiss_round? || tournament.number_of_single_elimination_rounds.positive?
    end

    # The winner announced on the feed, and the notice and days to pick the Road's ticket holders, come at the real end.
    def undo_early_finish(tournament)
      Post.where(event: tournament, kind: "result").destroy_all
      return if tournament.road_auto_given_at

      Notification.where(kind: "road_tickets_due", subject: tournament).delete_all
      tournament.update_columns(road_due_at: nil, road_notified_at: nil) # rubocop:disable Rails/SkipsModelValidations
    end
    private :back_to, :early?, :undo_early_finish
  end
end
