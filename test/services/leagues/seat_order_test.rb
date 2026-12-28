# frozen_string_literal: true

require "test_helper"

module Leagues
  # The seats of a league table when the players have different numbers of games (issue #626).
  class SeatOrderTest < ActiveSupport::TestCase
    setup do
      @league = LeagueBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
      @players = @league.event_participants.order(:created_at).to_a
    end

    test "who joins late is not first again and again: first seats follow the games played" do
      rng = Random.new(28)
      often = @players.first(8)
      late = @players.last(4)
      24.times { play(often.sample(4, random: rng), rng) }
      32.times { |i| play([late[i % 4], *often.sample(3, random: rng)], rng) }

      @players.each do |player|
        seats = seats_of(player)
        (1..4).each do |seat|
          assert_in_delta seats.size / 4.0, seats.count(seat), 1.5, "seat #{seat} of #{seats.size} games: #{seats}"
        end
      end
      assert_equal([8] * 4, late.map { |player| seats_of(player).size })
      late.each { |player| assert_operator seats_of(player).first(4).count(1), :<=, 2 }
    end

    test "who was first less than their part of the games is first, whoever has fewer first seats in all" do
      a, b, c, d = @players
      seats!(a, [1, 2, 3, 4, 2, 3, 4, 2]) # 1 of 8: a first seat short
      seats!(b, [1])                      # 1 of 1: more than their part
      seats!(c, [1, 2, 3, 4])
      seats!(d, [2])                      # 0 of 1: a quarter short

      10.times { |seed| assert_equal a, order([a, b, c, d], seed).first }
    end

    test "with no games, or all even, the seats are drawn" do
      firsts = Array.new(40) { |seed| order(@players.first(4), seed).first }
      assert_equal 4, firsts.uniq.size
      assert_equal order(@players.first(4), 7), order(@players.first(4), 7)
    end

    test "a game of three counts a third for each of its seats, and nothing for seat 4" do
      a, b, c, d = @players
      3.times { |i| seat!([a, b, c].rotate(i)) } # one of each seat for the three
      surplus = SeatSurplus.for(@league, [a.id, d.id])

      assert_equal({ 1 => 0, 2 => 0, 3 => 0, 4 => 0 }, surplus[a.id])
      assert_equal({ 1 => 0, 2 => 0, 3 => 0, 4 => 0 }, surplus[d.id])
      seat!([a, b, c])
      assert_equal({ 1 => 2/3r, 2 => -1/3r, 3 => -1/3r, 4 => 0 }, SeatSurplus.for(@league, [a.id])[a.id])
      assert_equal 3, SeatOrder.call(league: @league, participants: [a, b, c]).size
      assert_not_equal a, SeatOrder.call(league: @league, participants: [a, b, c]).first
    end

    test "even after games of three only, a player among newcomers is drawn any of the four seats" do
      a, *new = @players.first(4)
      3.times { |i| seat!([a, *@players.last(2)].rotate(i)) }
      [[a, *new], [*new, a]].each do |table|
        assert_equal [0, 1, 2, 3], Array.new(60) { |seed| order(table, seed).index(a) }.uniq.sort
      end
    end

    test "a table that fills on the site is seated by this rule" do
      a, b, c, d = @players
      seats!(a, [1, 2, 3, 4, 2, 3, 4, 2])
      seats!(b, [1])
      seats!(c, [1, 2, 3, 4])
      seats!(d, [2])

      pod = LeagueBuilder.fill_table!(@league, [d, c, b, a])
      assert_equal a, pod.seatings.find_by(order: 1).event_participant
      assert_equal %w[fair], pod.seatings.map(&:assigned_by).uniq
    end

    test "only this league's games count" do
      other = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      LeagueBuilder.fill_table!(other, other.event_participants.to_a)
      assert_equal [0], SeatSurplus.for(@league, other.event_participants.ids).values.flat_map(&:values).uniq
    end

    private

    def order(players, seed) = SeatOrder.call(league: @league, participants: players, rng: Random.new(seed))
    def play(players, rng) = seat!(SeatOrder.call(league: @league, participants: players, rng: rng))

    def seat!(players)
      round = LeagueGameRound.create!(event: @league, number: @league.rounds.maximum(:number).to_i + 1,
                                      is_play_round: true, published: true, started_at: Time.current)
      pod = round.pods.create!(number: 1, size: players.size)
      players.each.with_index(1) { |player, seat| pod.seatings.create!(event_participant: player, order: seat) }
    end

    # The player's games so far, by the seat they had in each; the rest of each table are people of no matter.
    def seats!(player, seats)
      seats.each { |seat| seat!(@players.last(3).dup.insert(seat - 1, player)) }
    end

    def seats_of(player)
      Seating.where(event_participant: player).joins(pod: :round).order("rounds.number").pluck(:order)
    end
  end
end
