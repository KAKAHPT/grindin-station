# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

module Organizer
  # Hide finished: one switch per tournament, over the round's tables, that takes the finished ones off that page and
  # off the TV screen.
  class FinishedTablesTest < ActionDispatch::IntegrationTest
    include NoInternetEvent
    include ActiveJob::TestHelper

    setup do
      @tournament = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: 5.minutes.ago)
      @first, @second, @third = @round.pods.order(:number).to_a
      sign_in(users(:organizer_user))
    end

    test "the switch is off at first; turned on, it is kept for the tournament and comes back to the round" do
      get round_page
      assert_select "[data-hide-finished] [role=switch][aria-checked=false]"
      assert_select "[data-round-tables][data-hiding]", 0

      patch finished_tables, params: { hide: "true" }
      assert_redirected_to round_page
      assert_predicate @tournament.reload, :hide_finished_tables

      get round_page
      assert_select "[data-hide-finished] [role=switch][aria-checked=true]"
      assert_select "[data-round-tables][data-hiding]"

      patch finished_tables, params: { hide: "false" }
      assert_not @tournament.reload.hide_finished_tables
    end

    test "a table still to finish is marked: playing, with a result to confirm, disputed or with a judge called" do
      report(@first)
      report(@second)
      get round_page
      assert_equal [@third.id], open_tables

      @first.update!(disputed: true)
      @tournament.judge_calls.create!(pod: @second, participant: @second.event_participants.first,
                                      reason: "Priority", status: "open")
      get round_page
      assert_equal [@first, @second, @third].map(&:id).sort, open_tables.sort
    end

    test "no switch before the start nor on a closed round, which always show every table" do
      @tournament.update!(hide_finished_tables: true)
      @round.update!(started_at: nil)
      get round_page
      assert_select "[data-hide-finished]", 0
      assert_select "[data-round-tables][data-hiding]", 0

      @round.update_columns(started_at: 1.hour.ago, finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      get round_page
      assert_select "[data-hide-finished]", 0
      assert_select "[data-round-tables][data-hiding]", 0
    end

    test "judges and scorekeepers press it too; a caster sees every table and cannot, nor can somebody else" do
      %w[judge scorekeeper].each do |role|
        sign_in(staff_member(@tournament, role))
        patch finished_tables, params: { hide: "true" }
        assert_predicate @tournament.reload, :hide_finished_tables, role
        @tournament.update!(hide_finished_tables: false)
      end

      @tournament.update!(hide_finished_tables: true)
      sign_in(staff_member(@tournament, "caster"))
      get round_page
      assert_select "[data-hide-finished]", 0
      assert_select "[data-round-tables][data-hiding]", 0
      patch finished_tables, params: { hide: "false" }
      assert_predicate @tournament.reload, :hide_finished_tables

      sign_in(@first.event_participants.first.player.user || users(:one))
      patch finished_tables, params: { hide: "false" }
      assert_predicate @tournament.reload, :hide_finished_tables
    end

    test "an older event whose settings are no longer valid can use it, and a copy starts with it off" do
      @tournament.update_columns(end_time: @tournament.start_time - 1.day) # rubocop:disable Rails/SkipsModelValidations
      patch finished_tables, params: { hide: "true" }
      assert_predicate @tournament.reload, :hide_finished_tables
      assert_not Events::Copy.build(@tournament).hide_finished_tables
    end

    test "turning it tells the other round pages and the TV screens at once" do
      stub = []
      sub = ActiveSupport::Notifications.subscribe("broadcast.action_cable") { |*, data| stub << data[:broadcasting] }
      perform_enqueued_jobs { patch finished_tables, params: { hide: "true" } }

      assert_includes stub, LiveBroadcasts.round_stream(@round.id, :pt)
      assert_includes stub, LiveBroadcasts.pairings_stream(@tournament.id, :en)
    ensure
      ActiveSupport::Notifications.unsubscribe(sub)
    end

    private

    def round_page = organizer_tournament_round_path(@tournament, @round)
    def finished_tables = finished_tables_organizer_tournament_round_path(@tournament, @round)
    def report(pod) = Results::Apply.call(pod: pod, type: "Win", winner: pod.event_participants.first)

    def open_tables
      css_select("[data-round-tables] [data-pod-open]").map { |state| state["id"][/\Apod_(.+)_state\z/, 1] }
    end
  end
end
