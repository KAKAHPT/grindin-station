# frozen_string_literal: true

require "test_helper"

module Tournaments
  class FixedTablesTest < ActiveSupport::TestCase
    setup do
      @tournament = TournamentBuilder.build(players: 16, organizer: event_organizers(:standard_organizer))
      @players = @tournament.event_participants.to_a
    end

    test "a player with a fixed table sits at it, and the pairing is the one made without it" do
      plain = groups(pair_round(1))
      @tournament.rounds.destroy_all
      @players.first.update!(fixed_table: 3)
      round = pair_round(1)

      assert_equal 3, pod_of(round, @players.first).number
      assert_equal plain, groups(round)
      assert_equal [1, 2, 3, 4], round.pods.map(&:number).sort
    end

    test "two fixed players paired together: one keeps the table, tables stay unique" do
      @players.first(2).zip([2, 4]).each { |player, table| player.update!(fixed_table: table) }
      round = @tournament.rounds.build(type: "SwissRound", number: 1)
      shared = round.pods.build(number: 1, size: 4)
      shared.candidates = @players.first(4)
      (2..4).each { |n| round.pods.build(number: n, size: 4).candidates = @players[((n - 1) * 4), 4] }

      FixedTables.call(round, Random.new(1))

      assert_includes [2, 4], shared.number
      assert_equal [1, 2, 3, 4], round.pods.map(&:number).sort
    end

    test "a fixed table the round does not have is left alone" do
      @players.first.update!(fixed_table: 9)
      round = pair_round(1)

      assert_equal [1, 2, 3, 4], round.pods.map(&:number).sort
    end

    test "one table is fixed for one player only" do
      @players.first.update!(fixed_table: 3)

      assert_not @players.second.update(fixed_table: 3)
      assert_not @players.second.update(fixed_table: 0)
    end

    private

    def pair_round(number)
      @tournament.rounds.create!(type: SwissRound, number: number).tap { |round| round.pods.reload }
    end

    def pod_of(round, participant)
      round.pods.find { |pod| pod.event_participants.include?(participant) }
    end

    def groups(round)
      round.pods.map { |pod| pod.seatings.map(&:event_participant_id).sort }.sort
    end
  end
end
