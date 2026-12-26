# frozen_string_literal: true

require "test_helper"

module Leagues
  # The league's steps pressed on an old page, and a cancellation answered while somebody else acts on the table (live
  # tests, 2026-12-26).
  class OldPageAndRacesTest < ActiveSupport::TestCase
    setup { @organizer = event_organizers(:standard_organizer) }

    test "Make the cut on a page that showed another size is refused, and nothing ends" do
      league = closed_league(players: 4)
      Leave.call(league: league, participant: league.event_participants.first, by: @organizer.user)

      error = assert_raises(Lifecycle::NotAllowed) { Lifecycle.make_cut(league.reload, by: @organizer.user, size: 4) }

      assert_equal "cut_changed", error.message
      assert_predicate league.reload, :closed?
    end

    test "with the size the page showed the cut is made" do
      league = closed_league(players: 4)

      Lifecycle.make_cut(league, by: @organizer.user, size: 4)

      assert_predicate league.reload, :finals?
    end

    test "nobody leaves, nor is taken out, while the cut is played" do
      league = closed_league(players: 16)
      Lifecycle.make_cut(league, by: @organizer.user)
      player = league.rounds.reload.last.seatings.first.event_participant

      error = assert_raises(Tables::NotAllowed) { Leave.call(league: league, participant: player, by: nil) }

      assert_equal "cut_playing", error.message
      assert_not player.reload.dropped?
    end

    private

    def closed_league(players:)
      LeagueBuilder.build(players: players, organizer: @organizer, state: :closed, top_cut_size: 16,
                          min_games_for_cut: 0)
    end
  end

  # Real connections: whoever answers a cancellation waits for the game before holding its table, as a report does. The
  # other way round the two stopped each other and one was lost.
  class CancellationInTurnTest < ActiveSupport::TestCase
    self.use_transactional_tests = false

    setup do
      @started = Time.current
      @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @players = @league.event_participants.order(:created_at).to_a
      @pod = LeagueBuilder.fill_table!(@league, @players)
      @table = @pod.league_table
      Tables::RequestCancel.call(table: @table, participant: @players[0], reason: "Wrong table")
    end

    teardown do
      players = Player.where(id: @players.map(&:player_id))
      @league.reload.destroy!
      players.find_each(&:destroy!)
      [Notification, AuditEvent].each { |model| model.where(created_at: @started..).delete_all }
    end

    test "approving a cancellation waits for the game without holding its table" do
      decision = nil
      Pod.transaction do
        Pod.lock.find(@pod.id)
        decision = in_a_thread { Tables::DecideCancel.call(table: LeagueTable.find(@table.id), by: nil, approve: true) }
        wait_until_blocked

        assert_nothing_raised { LeagueTable.lock("FOR UPDATE NOWAIT").find(@table.id) }
      end
      decision.join

      assert_equal "cancelled", @table.reload.state
    end

    private

    def in_a_thread(&block) = Thread.new { ActiveRecord::Base.connection_pool.with_connection(&block) }

    def wait_until_blocked
      Timeout.timeout(10) { sleep 0.02 until blocked? }
    end

    def blocked?
      Pod.connection.execute("SELECT pg_stat_clear_snapshot()")
      Pod.connection.uncached do
        Pod.connection.select_value(<<~SQL.squish).positive?
          SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'
        SQL
      end
    end
  end
end
