# frozen_string_literal: true

require "test_helper"

# The top bar's menu is the site's menu everywhere (owner, 2026-12-13, going back on "A + C"): inside a tournament or
# a league the event's pages are only in the event's own Menu bar, never mixed into the top bar's drawer.
class EventMenuInTopbarTest < ActionDispatch::IntegrationTest
  test "a tournament's pages keep the plain site menu" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    get play_standings_path(tournament.slug)

    assert_response :success
    assert_select "[data-topbar-event]", count: 0
    assert_select "#topbar-panel .topbar-sec", count: 0
    assert_select "#topbar-panel nav.topbar-links a[href=?]", events_path
    # The event's pages stay in the event's Menu bar.
    assert_select "[data-play-nav-drawer] a[href=?]", play_pairings_path(tournament.slug)
  end

  test "a league's pages keep the plain site menu" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    get league_path(league, tab: "tables")

    assert_response :success
    assert_select "[data-topbar-event]", count: 0
    assert_select "#topbar-panel .topbar-sec", count: 0
    assert_select "[data-league-menu-bar] a[href=?]", league_path(league.slug, tab: "standings")
  end

  test "pages outside an event keep the plain site menu" do
    get events_path
    assert_response :success
    assert_select "#topbar-panel nav.topbar-links"
    assert_select "[data-topbar-event]", count: 0
  end
end
