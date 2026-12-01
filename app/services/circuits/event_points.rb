# frozen_string_literal: true

module Circuits
  # One finished event's circuit points per player, from the circuit's rules (Circuits::Rules). Only players with a
  # final position (who played at least one round) count, and they also set the field size that picks the tier.
  # 1st, 2nd-4th and the rest of the top cut are paid from the tier; everyone else gets the participation points,
  # never both. "Rest of the cut" needs a cut actually played (players seated in its cut rounds). A split (the
  # organizer's mark on the circuit page, or a final with no winner) pays the final table the 2nd-4th points when the
  # rules allow it (never in 1v1). Reads only: Circuits::RebuildStandings writes.
  class EventPoints
    CUT_ROUNDS = %w[SingleEliminationRound LeagueCutRound].freeze
    # A cut table's winner is recorded as an Advance (Results::Apply); a Win only outside the cut.
    WINNER_TYPES = %w[Advance Win].freeze

    def initialize(event, rules)
      @event = event
      @rules = rules
    end

    # { player_id => points }
    def call
      placed = @event.event_participants.where.not(final_position: nil).pluck(:player_id, :final_position)
      tier = @rules.tier_for(placed.size)
      cut = cut_size
      split = split?
      placed.to_h { |player_id, position| [player_id, points_for(position, tier, cut, split)] }
    end

    private

    def points_for(position, tier, cut, split)
      return tier[:second_to_fourth] if split && position <= 4
      return tier[:first] if position == 1
      return tier[:second_to_fourth] if position <= 4
      return tier[:rest_of_cut] if position <= cut

      @rules.participation
    end

    def cut_rounds = @event.rounds.where(type: CUT_ROUNDS)

    # Players seated in the cut rounds: 0 when no cut was played.
    def cut_size
      Seating.joins(:pod).where(pods: { round_id: cut_rounds.select(:id) }).distinct.count(:event_participant_id)
    end

    def split?
      return false unless @rules.split_final? && !@event.one_v_one?

      return true if @event.split_final

      final = cut_rounds.order(:number).last
      final.present? && final.results.where(type: WINNER_TYPES).none?
    end
  end
end
