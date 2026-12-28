# frozen_string_literal: true

module Leagues
  # The seats of a league table that has just filled: the order that leaves every player closest to an even share of
  # each seat over the games they played (issue #626). Orders as good as each other are drawn. Tournaments, where all
  # have as many games, keep Tournaments::SeatAssigner.
  module SeatOrder
    def self.call(league:, participants:, rng: Random.new)
      surplus = SeatSurplus.for(league, participants.map(&:id))
      by_cost =
        participants.permutation.group_by do |order|
          order.each.with_index(1).sum { |participant, seat| surplus[participant.id][seat] }
        end
      by_cost.min_by(&:first).last.sample(random: rng)
    end
  end
end
