# frozen_string_literal: true

require "test_helper"

# The organizer picks how the event names its players (owner, 2026-12-22), on a tournament's Settings and a league's
# form; Name stays the default.
class PlayerNamesSettingsTest < ActionDispatch::IntegrationTest
  setup do
    post session_path, params: { session: { email_address: "organizer@example.com", password: "password123" } }
  end

  test "a tournament's Settings offer Name, Discord and Name / Discord" do
    tournament = events(:medium_tournament)
    get edit_organizer_tournament_path(tournament)
    assert_select "select[name='tournament[player_names]'] option", 3
    assert_select "select[name='tournament[player_names]'] option[selected][value=name]"

    patch organizer_tournament_path(tournament), params: { tournament: { player_names: "both" } }
    assert_equal "both", tournament.reload.player_names
  end

  test "a league's form offers the same choice" do
    league = leagues(:standard_league)
    get edit_organizer_league_path(league)
    assert_select "select[name='league[player_names]'] option", 3

    patch organizer_league_path(league), params: { league: { player_names: "discord" } }
    assert_equal "discord", league.reload.player_names
  end

  test "an unknown choice is refused" do
    tournament = events(:medium_tournament)
    patch organizer_tournament_path(tournament), params: { tournament: { player_names: "nick" } }
    assert_response :unprocessable_entity
    assert_equal "name", tournament.reload.player_names
  end
end
