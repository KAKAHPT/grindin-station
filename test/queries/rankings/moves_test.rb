# frozen_string_literal: true

require "test_helper"
require_relative "../../support/rankings_fixture"

module Rankings
  # The places moved with the latest event each leaderboard counts.
  class MovesTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    include RankingsFixture

    setup { build_rankings_world }

    test "the Elo: each place beside the one before the latest tournament" do
      before = places(:elo)
      play(@diogo, day: 2)
      after = places(:elo)

      assert_equal before.to_h { |name, place| [name, place - after.fetch(name)] }, moves(:elo)
      assert_equal 2, moves(:elo).fetch("Diogo")
    end

    test "the same after another rebuild, and after two tournaments in one rebuild" do
      play(@diogo, day: 2, times: 2)
      kept = moves(:elo)
      assert_equal expected_elo_moves, kept
      Rebuild.call
      assert_equal kept, moves(:elo)
    end

    test "under ten games one comes after the others, before and now" do
      play(@bruno, day: 1, times: 7)
      assert Board.new({}).elo.all?(&:provisional)
      fresh = [@ana, @bruno, new_user("Nova"), new_user("Rui")]
      rankings_event(fresh, winner: @bruno, organizer: @standard, year: @this_year)
        .update_columns(start_time: Time.zone.local(@this_year, 7, 20)) # rubocop:disable Rails/SkipsModelValidations
      Rebuild.call

      assert_equal [false, false, true, true, true, true], Board.new({}).elo.map(&:provisional)
      assert_equal expected_elo_moves, moves(:elo)
    end

    test "the points and the teams move with a league too, the Elo does not" do
      play(@diogo, day: 2)
      elo = moves(:elo)
      lists = %i[points teams_board].index_with { |kind| places(kind) }
      league = play(@carla, day: 3)
      Event.where(id: league).update_all(type: "League") # rubocop:disable Rails/SkipsModelValidations
      RankingContribution.where(event_id: league).delete_all
      Rebuild.call
      RankingContribution.where(event_id: league, player: @carla.player).update_all(points: 90) # rubocop:disable Rails/SkipsModelValidations

      assert_equal elo, moves(:elo)
      lists.each do |kind, before|
        now = places(kind)
        assert_equal before.to_h { |name, place| [name, place - now.fetch(name)] }, moves(kind)
      end
      assert_equal 1, moves(:teams_board).fetch("Madrid Mana")
    end

    test "the points: a win worth more than the gap passes the others" do
      play(@bruno, day: 2)
      play(@bruno, day: 3)
      # Ana 26, Bruno 13 and then 26: equal points and wins, the name decides; a third win passes her.
      assert_equal 0, moves(:points).fetch("Bruno")
      play(@bruno, day: 4)

      assert_equal({ "Bruno" => 1, "Ana" => -1 }, moves(:points).slice("Bruno", "Ana"))
    end

    test "the order is the events' own: an older tournament added later is not the latest" do
      latest = play(@diogo, day: 20).last
      play(@bruno, day: 10)

      assert_equal latest, Board.new({}).latest_event(rated: true)
      assert_equal expected_elo_moves, moves(:elo)
    end

    test "a result corrected later leaves the places before the latest tournament as they would have been" do
      event = Event.find(play(@bruno, day: 2).sole)
      entries = event.event_participants.index_by(&:player_id)
      event.rounds.sole.results.each do |result|
        winner = result.event_participant_id == entries.fetch(@diogo.player.id).id
        result.update_columns(type: winner ? "Win" : "Loss") # rubocop:disable Rails/SkipsModelValidations
      end
      Rebuild.call

      assert_equal expected_elo_moves, moves(:elo)
      assert_operator moves(:elo).fetch("Diogo"), :>, 0
    end

    test "who is new has no move, and the first event of a season moves nobody" do
      nova = new_user("Nova Player")
      event = rankings_event([nova, @bruno, @carla, @diogo], winner: nova, organizer: @standard, year: @this_year)
      event.update_columns(start_time: Time.zone.local(@this_year, 7, 1)) # rubocop:disable Rails/SkipsModelValidations
      Rebuild.call

      %i[elo points].each { |kind| assert_not_includes moves(kind), "Nova" }
      assert_empty Moves.call(board = Board.new({ season: @last_year }), :elo, board.elo)
      assert_empty Moves.call(Board.new({ season: "1999", play: "pauper" }), :elo, [])
    end

    test "a latest tournament without results moves nobody" do
      play(@diogo, day: 2)
      empty = TournamentBuilder.build(players: 4, organizer: @standard, state: :finished)
      seat_users(empty, [@ana, @bruno, @carla, @diogo], @ana)
      empty.update_columns(start_time: Time.zone.local(@this_year, 8, 1)) # rubocop:disable Rails/SkipsModelValidations
      Rebuild.call

      %i[elo points].each { |kind| assert_equal [0], moves(kind).values.uniq }
    end

    test "two players with one name and the same numbers keep their places" do
      play(@ana, day: 2)
      User.where(id: [@bruno, @carla, @diogo]).update_all(name: "Removed player") # rubocop:disable Rails/SkipsModelValidations
      play(@ana, day: 3)

      %i[points elo].each do |kind|
        board = Board.new({})
        assert_equal [0], Moves.call(board, kind, board.public_send(kind)).values.uniq
      end
    end

    test "a filtered list moves within itself" do
      play(@bruno, day: 2)
      play(@bruno, day: 3)
      play(@bruno, day: 4)

      assert_equal({ "Bruno" => 1, "Ana" => -1 }, moves(:points, country: "PT"))
      assert_equal %w[Ana Bruno].to_set, moves(:elo, country: "PT").keys.to_set
    end

    private

    # Finished pods of the four, one after the other from that day of July; their ids.
    def play(winner, day:, times: 1)
      ids =
        Array.new(times) do |index|
          event = rankings_event([@ana, @bruno, @carla, @diogo], winner: winner, organizer: @standard,
                                                                 year: @this_year)
          event.update_columns(start_time: Time.zone.local(@this_year, 7, day + index)) # rubocop:disable Rails/SkipsModelValidations
          event.id
        end
      Rebuild.call
      ids
    end

    def name_of(row) = row.respond_to?(:user) ? row.user.name.split.first : row.team

    def places(kind)
      Board.new({}).public_send(kind).each_with_index.to_h { |row, index| [name_of(row), index] }
    end

    def moves(kind, **filters)
      board = Board.new(filters)
      rows = board.public_send(kind)
      names = rows.to_h { |row| [kind == :teams_board ? row.team : row.player.id, name_of(row)] }
      Moves.call(board, kind, rows).transform_keys { |key| names.fetch(key) }
    end

    # The same from scratch: the ratings as if the latest tournament had not been played.
    def expected_elo_moves
      after = places(:elo)
      latest = Event.find(Board.new({}).latest_event(rated: true))
      before = nil
      ActiveRecord::Base.transaction(requires_new: true) do
        latest.update_columns(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
        Rebuild.call
        before = places(:elo)
        raise ActiveRecord::Rollback
      end
      before.to_h { |name, place| [name, place - after.fetch(name)] }
    end
  end
end
