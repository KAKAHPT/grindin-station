# frozen_string_literal: true

require "test_helper"

module Organizer
  # A league whose end date has passed (owner on staging, 2026-12-13): he started one after its end, it showed
  # "In play" and nobody could open a table. Starting it is refused with the reason, the banner says why no table
  # opens and links to Edit, and closing it is always possible.
  class LeagueEndedTest < ActionDispatch::IntegrationTest
    setup do
      @organizer = event_organizers(:standard_organizer)
      post session_path, params: { session: { email_address: @organizer.user.email_address, password: "password123" } }
    end

    test "starting a league whose end date has passed is refused with the reason" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open,
                                   start_time: 1.week.ago, end_time: 1.hour.ago)

      assert_raises(Leagues::Lifecycle::NotAllowed) { Leagues::Lifecycle.start(league, by: @organizer.user) }
      patch transition_organizer_league_path(league), params: { to: "play" }

      assert_redirected_to organizer_league_path(league)
      assert_equal I18n.t("league_desk.e_ended"), flash[:alert]
      assert league.reload.registration_open?
    end

    test "the banner of a league not started yet whose end has passed says so and links to Edit" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open,
                                   start_time: 1.week.ago, end_time: 1.hour.ago)

      get organizer_league_path(league)

      ended = I18n.t("league_desk.ended_start")
      assert_select "[data-league-desk] [data-league-ended]", text: /#{Regexp.escape(ended)}/
      assert_select "[data-league-ended] a[href=?]", organizer_league_path(league, tab: "edit")
    end

    test "a league in play past its end: the banner says no table opens, and it can still be closed" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :play,
                                   start_time: 1.week.ago, end_time: 1.hour.ago)

      get organizer_league_path(league)

      assert_select "[data-league-ended]", text: /#{Regexp.escape(I18n.t('league_desk.ended_play'))}/
      assert_select "[data-league-ended] a[href=?]", organizer_league_path(league, tab: "edit")
      assert_select ".lg-hint", text: I18n.t("league_desk.extend_hint"), count: 0
      assert_select "[data-league-step=closing]"

      patch transition_organizer_league_path(league), params: { to: "closing" }
      assert league.reload.closed?
    end

    test "a league in play before its end keeps the plain hint" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :play)

      get organizer_league_path(league)

      assert_select "[data-league-ended]", 0
      assert_select ".lg-hint", text: I18n.t("league_desk.extend_hint")
    end

    test "with the end date moved forward the league starts" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open,
                                   start_time: 1.week.ago, end_time: 1.hour.ago)
      league.update!(end_time: 1.week.from_now)

      patch transition_organizer_league_path(league), params: { to: "play" }

      assert league.reload.play?
      assert league.tables_open?
    end
  end
end
