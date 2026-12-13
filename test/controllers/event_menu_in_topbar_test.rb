# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-13 (option "A + C"): inside a tournament or a league, the site menu of the top bar starts with the
# event's own pages ("This event"), so a player who taps it by mistake finds their way back at once. Everywhere else,
# Organizer mode included, the site menu stays as it was.
class EventMenuInTopbarTest < ActionDispatch::IntegrationTest
  test "a tournament's pages put the event's pages first in the site menu" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    get play_standings_path(tournament.slug)

    assert_response :success
    assert_select "#topbar-panel [data-topbar-event]" do
      assert_select ".topbar-sec", text: I18n.t("topbar.this_event")
      assert_select "a[href=?]", play_event_path(tournament.slug), text: I18n.t("play.nav.event")
      assert_select "a[href=?]", play_pairings_path(tournament.slug), text: I18n.t("play.nav.pairings")
      assert_select "a.on[aria-current=page][href=?]", play_standings_path(tournament.slug),
                    text: I18n.t("play.nav.standings")
    end
    # The site's own links follow under their heading, all still there.
    assert_select "#topbar-panel [data-topbar-event] + .topbar-sec", text: I18n.t("app.name")
    assert_select "#topbar-panel nav.topbar-links a[href=?]", events_path
  end

  test "a league's tabs are the event's pages in the site menu" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    get league_path(league, tab: "tables")

    assert_response :success
    assert_select "#topbar-panel [data-topbar-event]" do
      assert_select "a", count: 6
      assert_select "a.on[aria-current=page][href=?]", league_path(league, tab: "tables"),
                    text: I18n.t("leagues.tabs.tables")
      assert_select "a[href=?]", league_path(league), text: I18n.t("leagues.tabs.about")
    end
  end

  test "pages outside an event keep the plain site menu" do
    get events_path
    assert_response :success
    assert_select "#topbar-panel nav.topbar-links"
    assert_select "[data-topbar-event]", count: 0
    assert_select "#topbar-panel .topbar-sec", count: 0
  end

  test "Organizer mode keeps the plain site menu" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    get organizer_league_path(league)

    assert_response :success
    assert_select "[data-topbar-event]", count: 0
  end
end
