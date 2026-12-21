# frozen_string_literal: true

require "test_helper"

module Organizer
  # Owner on a phone, 2026-12-21: suspend a league player from tables for 1, 3 or 7 days or until a date, with a reason
  # they see; organizer and judge only; the player reads it on the league page.
  class LeaguePlayerSuspensionTest < ActionDispatch::IntegrationTest
    setup do
      @organizer = event_organizers(:standard_organizer)
      @league = LeagueBuilder.build(players: 5, organizer: @organizer)
      @players = @league.event_participants.order(:created_at).to_a
      @player = @players.first
    end

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def staff(role)
      user = User.create!(name: "Staff #{role}", email_address: "#{role}-#{SecureRandom.hex(3)}@example.com",
                          password: "password123")
      @league.event_staff.create!(user: user, role: role)
      user
    end

    test "suspend for 3 days, then lift" do
      sign_in @organizer.user
      patch organizer_league_player_suspension_path(@league, @player), params: { days: "3", reason: "No show" }

      assert_redirected_to organizer_league_path(@league, tab: "players")
      assert_in_delta 3.days.from_now, @player.reload.suspended_until, 5
      get organizer_league_player_path(@league, @player)
      assert_select "[data-sheet-suspended]", text: /No show/
      assert_select "form[action='#{organizer_league_player_suspension_path(@league, @player)}'] " \
                    "input[name=_method][value=delete]"

      delete organizer_league_player_suspension_path(@league, @player)

      assert_not @player.reload.suspended?
    end

    test "suspend until a date: to the end of that day in the league's zone" do
      sign_in @organizer.user
      day = 10.days.from_now.to_date
      patch organizer_league_player_suspension_path(@league, @player),
            params: { days: "date", until: day.iso8601, reason: "Conduct" }

      assert_equal day, @player.reload.suspended_until.to_date
    end

    test "a refusal comes back as an alert and changes nothing" do
      sign_in @organizer.user
      patch organizer_league_player_suspension_path(@league, @player), params: { days: "3", reason: "" }

      assert_redirected_to organizer_league_path(@league, tab: "players")
      assert_predicate flash[:alert], :present?
      assert_not @player.reload.suspended?
    end

    test "a judge suspends; a scorekeeper sees the sheet without suspending; a caster has no sheet" do
      sign_in staff("judge")
      patch organizer_league_player_suspension_path(@league, @player), params: { days: "1", reason: "Late" }

      assert_predicate @player.reload, :suspended?

      delete session_path
      sign_in staff("scorekeeper")
      get organizer_league_player_path(@league, @player)

      assert_response :success
      assert_select "form[action='#{organizer_league_player_suspension_path(@league, @player)}']", 0
      delete organizer_league_player_suspension_path(@league, @player)

      assert_predicate @player.reload, :suspended?

      delete session_path
      sign_in staff("caster")
      get organizer_league_player_path(@league, @player)

      assert_redirected_to organizer_root_url
    end

    test "another organizer's league is out of reach" do
      other = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer))
      other.update_columns(event_organizer_id: EventOrganizer.where.not(id: @organizer.id).first&.id) # rubocop:disable Rails/SkipsModelValidations
      sign_in @organizer.user
      get organizer_league_player_path(other, other.event_participants.first)

      assert_response :redirect
    end

    test "the suspended player reads it on the league page, and cannot open a table" do
      @player.update!(suspended_until: 2.days.from_now, suspension_reason: "Left without a word")
      @player.player.user.update!(password: "password123")
      sign_in @player.player.user
      get league_path(@league.slug, tab: "tables")

      assert_select "[data-league-suspended]", text: /Left without a word/
      post league_tables_path(@league)

      assert_equal I18n.t("leagues.tables.not_allowed.suspended"), flash[:alert]
    end
  end
end
