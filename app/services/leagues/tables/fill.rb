# frozen_string_literal: true

module Leagues
  module Tables
    # The table has its four players (or three, started by its opener in a league with pods of three): it becomes a
    # game of the league. One LeagueGameRound with a single pod
    # is created, already started; the seat order is the fair one over the players' games in this league (SeatOrder).
    # Called by Join inside its transaction, with the table locked.
    class Fill
      def self.call(table:) = new(table).call

      def initialize(table)
        @table = table
        @league = table.league
      end

      def call
        @league.lock!(Round::STEP_LOCK) # one game round number at a time; no stronger than Join took it
        pod = round.pods.create!(number: 1, size: @table.seats.count)
        seat(pod)
        @table.update!(state: "filled", pod: pod, filled_at: Time.current)
        Notify.participants(pod, kind: "league_table_full", subject: pod)
        pod
      end

      private

      def round
        LeagueGameRound.create!(event: @league, number: @league.rounds.maximum(:number).to_i + 1,
                                is_play_round: true, published: true, started_at: Time.current)
      end

      def seat(pod)
        SeatOrder.call(league: @league, participants: @table.participants.to_a)
          .each.with_index(1) do |participant, position|
          pod.seatings.create!(event_participant: participant, order: position, assigned_by: "fair")
        end
      end
    end
  end
end
