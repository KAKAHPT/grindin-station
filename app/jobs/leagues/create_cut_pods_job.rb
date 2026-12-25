# frozen_string_literal: true

module Leagues
  # Pods of a league's cut round. The first round takes the league's qualified field (League#cut_field) and
  # eliminates everyone else; the later rounds pair whoever advanced, like a tournament.
  class CreateCutPodsJob < Tournaments::CreateSingleEliminationPodsJob
    private

    def initialize_players # rubocop:disable Metrics/AbcSize
      return later_stage unless first_stage?

      everyone = Tournaments::PlayerSorter.new(@round).sorted_players
      qualified = @round.event.cut_field.map(&:id)
      continuing =
        everyone.select { |player| qualified.first(players_making_the_cut).include?(player.id) }
          .sort_by { |player| qualified.index(player.id) }
      paired = continuing.last(players_playing)
      [continuing - paired, paired, everyone - continuing]
    end

    # Whoever is still in, in the standings' order: the points alone would leave ties to a draw.
    def later_stage
      place = @round.event.ranked_participants.map(&:id).each_with_index.to_h
      advanced, paired, eliminated = Tournaments::CreateSingleEliminationPodsJob.instance_method(:initialize_players)
        .bind_call(self)
      [advanced, paired.sort_by { |player| place.fetch(player.id) }, eliminated]
    end

    def first_stage? = @round.number == @round.event.number_of_swiss_rounds + 1
  end
end
