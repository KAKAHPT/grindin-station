# frozen_string_literal: true

require "test_helper"

module Leagues
  # Owner on a phone, 2026-12-21: the organizer suspends a league player for a while (1, 3 or 7 days or until a date)
  # with a reason the player sees. A suspended player cannot open or join a table (on the site or on Discord, which
  # go through the same services); the games already played stay; the suspension ends by itself or when lifted.
  class SuspensionTest < ActiveSupport::TestCase
    setup do
      @league = LeagueBuilder.build(players: 5, organizer: event_organizers(:standard_organizer))
      @players = @league.event_participants.order(:created_at).to_a
      @player = @players.first
      @by = users(:organizer_user)
    end

    def suspend(participant = @player, until_at: 3.days.from_now, reason: "Left a table without a word")
      Suspend.call(league: @league, participant: participant, until_at: until_at, reason: reason, by: @by)
    end

    test "a suspension keeps its end and reason, is audited and tells the player" do
      suspend

      @player.reload

      assert @player.suspended?
      assert_in_delta 3.days.from_now, @player.suspended_until, 5
      assert_equal "Left a table without a word", @player.suspension_reason
      assert AuditEvent.exists?(action: "league_player_suspended", subject_id: @player.id)
      assert Notification.exists?(user: @player.player.user, kind: "league_suspended")
    end

    test "leaving before the start does not shake a suspension off" do
      league = LeagueBuilder.build(players: 3, organizer: event_organizers(:standard_organizer),
                                   state: :registration_open)
      player = league.event_participants.first
      Suspend.call(league: league, participant: player, until_at: 3.days.from_now, reason: "x", by: @by)

      Leave.call(league: league, participant: player, by: player.player.user)

      assert player.reload.dropped?
      assert player.suspended?
      assert_raises(Registrations::AlreadyEnrolled) { Registrations::Enroll.call(event: league, player: player.player) }
    end

    test "a player suspended at their waiting table does not start it with three" do
      @league.update!(pods_of_three: true)
      table = Tables::Open.call(league: @league, participant: @player)
      @players[1, 2].each { |other| Tables::Join.call(table: table, participant: other) }
      suspend

      error = assert_raises(Tables::NotAllowed) { Tables::StartWithThree.call(table: table, participant: @player.reload) }
      assert_equal "suspended", error.message
    end

    test "a suspended player can neither open nor join a table, and may again once it ends" do
      suspend
      error = assert_raises(Tables::NotAllowed) { Tables::Open.call(league: @league, participant: @player) }

      assert_equal "suspended", error.message

      table = Tables::Open.call(league: @league, participant: @players.second)
      error = assert_raises(Tables::NotAllowed) { Tables::Join.call(table: table, participant: @player) }

      assert_equal "suspended", error.message

      travel 4.days do
        assert_not @player.reload.suspended?
        fresh = Tables::Open.call(league: @league, participant: @players.third)

        assert Tables::Join.call(table: fresh, participant: @player)
      end
    end

    test "lifting ends it at once, audited, and tells the player" do
      suspend
      Lift.call(league: @league, participant: @player, by: @by)

      @player.reload

      assert_not @player.suspended?
      assert_nil @player.suspension_reason
      assert AuditEvent.exists?(action: "league_player_unsuspended", subject_id: @player.id)
      assert Notification.exists?(user: @player.player.user, kind: "league_suspension_lifted")
      assert Tables::Open.call(league: @league, participant: @player)
    end

    test "refused: no reason, a reason too long, an end in the past or more than a year away" do
      [{ reason: " " }, { reason: "x" * 301 }, { until_at: 1.minute.ago }, { until_at: nil },
       { until_at: 366.days.from_now }].each do |bad|
        error = assert_raises(Suspend::Refused) { suspend(**bad) }

        assert_predicate error.message, :present?
      end
      assert_not @player.reload.suspended?
    end

    test "refused for a player who left and for a finished league" do
      @players.last.update!(dropped: true)

      assert_raises(Suspend::Refused) { suspend(@players.last) }

      @league.update_column(:state, League.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations

      assert_raises(Suspend::Refused) { suspend }
    end

    test "a player at a table when suspended keeps that game" do
      table = Tables::Open.call(league: @league, participant: @player)
      suspend

      assert LeagueTableSeat.active.exists?(league_table: table, event_participant: @player)
    end
  end
end
