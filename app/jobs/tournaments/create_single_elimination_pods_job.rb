# frozen_string_literal: true

module Tournaments
  # Job to create pods for a round
  class CreateSingleEliminationPodsJob < ApplicationJob
    def perform(round)
      raise ArgumentError, "tournament has no top cut" unless round.event.rounds_info[:top]

      @round = round
      round.event.one_v_one? ? Tournaments::OneVOneBracket.call(round) : pair_multiplayer_cut!
    end

    private

    def pair_multiplayer_cut!
      @players_to_advance, @players_by_rank, @players_to_eliminate = initialize_players

      generate_pods!

      Tournaments::Strategies::SpreadMatcher.new(@round, @players_by_rank).match_players!

      @round.transaction do
        advance_players!
        eliminate_players!
        @round.pods.each(&:sit_participants!)
      end
    end

    def initialize_players # rubocop:disable Metrics/AbcSize
      sorted_players = Tournaments::PlayerSorter.new(@round).sorted_players
      in_the_cut, out = sorted_players.partition { |player| still_in_the_cut?(player) }
      players_continuing = in_the_cut[0...players_making_the_cut]
      players_to_eliminate = in_the_cut[players_making_the_cut..].to_a + out
      players_being_paired = players_continuing.drop(number_of_byes).last(players_playing)
      players_to_advance = players_continuing - players_being_paired

      [players_to_advance, players_being_paired, players_to_eliminate]
    end

    # After the first cut round only who went through the one before it: a loser penalised after the result, or a player
    # whose drop was undone meanwhile, is not marked Eliminated and would take a winner's seat.
    def still_in_the_cut?(player)
      cut_rounds_played = @round.number - @round.event.number_of_swiss_rounds - 1
      cut_rounds_played.zero? || player.number_of_advancements >= cut_rounds_played
    end

    def eliminate_players!
      @players_to_eliminate&.each do |player|
        Eliminated.create(round: @round, event_participant: player)
      end
    end

    def advance_players!
      @players_to_advance&.each do |player|
        Advance.create(round: @round, event_participant: player)
      end
    end

    def generate_pods!
      number_of_pods.times do |i|
        @round.pods.build(number: i + 1, size: @round.event.class::PREFERRED_POD_SIZE)
      end
    end

    def players_making_the_cut
      @round.event.rounds_info[:top][:players]
    end

    # The top seeds who skip this stage, also when fewer players than the cut are left.
    def number_of_byes
      stage_index.zero? ? Tournaments::TopCut::STAGES.dig(players_making_the_cut, 0, :byes).to_i : 0
    end

    def players_playing
      number_of_pods * @round.event.class::PREFERRED_POD_SIZE
    end

    def number_of_pods
      @round.event.rounds_info[:top][:pods][stage_index]
    end

    def stage_index = @round.number - @round.event.number_of_swiss_rounds - 1
  end
end
