# frozen_string_literal: true

module Tournaments
  # Swiss rounds, after the pairing and before the seats are written: a player with a fixed table (accessibility)
  # stays at that table. The pairing is not touched: the table the player landed on trades numbers with the fixed
  # one, so the opponents come to the player. Two such players paired together cannot both keep theirs: a seeded
  # draw picks one. A fixed table beyond the round's tables is left alone.
  class FixedTables
    def self.call(round, rng) = new(round, rng).call

    def initialize(round, rng)
      @round = round
      @rng = rng
      @pods = round.pods.to_a
    end

    def call
      settled = []
      fixed_players.each do |player, pod|
        target = @pods.find { |other| other.number == player.fixed_table }
        next if target.nil? || settled.include?(pod) || settled.include?(target)

        target.number, pod.number = pod.number, target.number
        settled << pod
      end
    end

    private

    # [player, their pod] for each seated player with a fixed table, in the draw's order.
    def fixed_players
      fixed = @pods.flat_map { |pod| pod.candidates.select(&:fixed_table).map { |player| [player, pod] } }
      fixed.sort_by { |player, _| player.id }.shuffle(random: @rng)
    end
  end
end
