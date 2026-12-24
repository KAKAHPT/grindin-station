# frozen_string_literal: true

module Rounds
  # Undoes the latest round: it goes, and the one before it opens again. The caller checks that it is the latest and
  # not the first, and audits it.
  module Undo
    def self.call(event, round)
      remove(round)
      reopened = event.rounds.reload.max_by(&:number)
      reopened.update!(finished_at: nil)
      ::Standings::Snapshot.discard(event, reopened.number)
      return unless event.single_elimination? && event.rounds.none?(SingleEliminationRound)

      # The one step back the state machine allows: undoing the first cut round. No state side effects apply.
      event.update_columns(state: Tournament.states[:swiss], updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end

    # The round with its tables and results. The results that corrections had replaced go first: each would count as
    # current again the moment the one that replaced it is gone, and a player has one current result per round.
    def self.remove(round)
      ActiveRecord::Associations::Preloader.new(records: [round], associations: { pods: :seatings }).call
      Result.where(round_id: round.id).where.not(superseded_by_id: nil).delete_all
      round.destroy!
    end
  end
end
