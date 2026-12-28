# frozen_string_literal: true

module Leagues
  # How far each player is above their fair part of each seat in the league's games:
  # { participant id => { seat => times sat there, less 1/4 of their games of four and 1/3 of their games of three } }.
  # Below zero: that seat is owed. By part of the games, not by times: in a league some play far more than others.
  module SeatSurplus
    SEATS = (1..4)

    def self.for(league, participant_ids)
      games(league, participant_ids)
        .each_with_object(participant_ids.index_with { SEATS.index_with(0r) }) do |((id, seat, size), times), surplus|
          surplus[id][seat] += times
          (1..size).each { |each_seat| surplus[id][each_seat] -= times.quo(size) }
        end
    end

    # { [participant id, seat, players at the table] => games }
    def self.games(league, participant_ids)
      Seating.joins(pod: :round)
        .where(rounds: { event_id: league.id, type: "LeagueGameRound" }, event_participant_id: participant_ids)
        .group(:event_participant_id, :order, "pods.size").count
    end
    private_class_method :games
  end
end
