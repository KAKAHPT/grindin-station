# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode's entrance as a control panel (owner's option C, 2026-12-13): a slim bar, four counters, then the
  # activity (Needs you and What happened; on phones one list with a Filter button and its small menu), Up next and
  # Create.
  class DashboardPanelTest < ActionDispatch::IntegrationTest
    setup do
      @user = users(:organizer_user)
      @user.update!(password: "password123")
      @tournament = TournamentBuilder.build(players: 6, organizer: event_organizers(:standard_organizer))
      post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    end

    test "four counters: need you, live now, registrations today, this month" do
      Notification.create!(user: @user, kind: "judge_call", subject: @tournament)

      get organizer_root_path

      assert_select "[data-dashboard-counters] [data-counter]", 4
      assert_select "[data-counter=need_you] b", text: "1"
      assert_select "[data-counter=live] b", text: /\A\d+\z/
      assert_select "[data-counter=registrations] b", text: /\A\+?\d+\z/
      assert_select "[data-counter=this_month] b", text: /\A\d+\z/
    end

    test "without alerts switched on there is no Need you counter and no Needs you box" do
      @user.update!(organizer_alerts: false)

      get organizer_root_path

      assert_select "[data-dashboard-counters] [data-counter]", 3
      assert_select "[data-counter=need_you]", count: 0
      assert_select "#organizer_alerts", count: 0
    end

    test "What happened lists the day's registrations, each line to the event's organizer page" do
      get organizer_root_path

      assert_select "[data-dashboard-happened] a[data-act-group=players][href=?]",
                    organizer_tournament_path(@tournament), text: /6 registrations/
    end

    test "a round started and tables reported are lines of their own" do
      round = @tournament.rounds.create!(type: SwissRound, number: 1)
      round.update_columns(started_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0 })

      get organizer_root_path

      lines = css_select("[data-dashboard-happened] a[data-act-group]").map { |line| line.text.squish }
      assert(lines.any? { |line| line.include?("Round 1 started") }, lines.inspect)
      assert(lines.any? { |line| line.include?("Round 1 closed") }, lines.inspect)
      assert(lines.any? { |line| line.include?("1 table reported · Round 1") }, lines.inspect)
    end

    test "the Filter button opens a small menu with every kind" do
      get organizer_root_path

      assert_select "[data-controller~=activity-filter] button[data-act-filter-toggle]"
      %w[all needs players rounds results].each do |kind|
        assert_select "[data-act-filter-menu] button[data-act-filter=#{kind}]"
      end
    end

    # Owner, 2026-12-13: Create is the first thing, one button at the top that opens a short list to pick from (as the
    # Actions button on an event's banner), not a box of three buttons at the end.
    test "Create is one button in the top bar that opens the new tournament, league and circuit" do
      get organizer_root_path

      assert_select "[data-dashboard-profile] details[data-dashboard-create][data-controller=seat-menu]", 1 do
        assert_select "summary", text: /Create/
        assert_select "a[data-create-kind]", 3
        assert_select "a[data-create-kind=tournaments][href=?]", new_organizer_tournament_path
        assert_select "a[data-create-kind=leagues][href=?]", new_organizer_league_path
        assert_select "a[data-create-kind=circuits][href=?]", new_organizer_circuit_path
      end
      assert_select "a.od-new", 0
    end

    # Owner, 2026-12-16: a quiet day shows nothing, no line saying so.
    test "a quiet day shows no line of What happened" do
      travel 3.days do
        get organizer_root_path

        assert_select "[data-dashboard-happened][data-act-none]"
        assert_select "[data-dashboard-happened] [data-act-group]", count: 0
        assert_select "[data-dashboard-happened]", text: /\S/, count: 0
      end
    end
  end
end
