# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-10: in Organizer mode, going round an event's tabs (Overview, Roster, Judge Center, Staff…) shook
# the page up and down from the second round on. Turbo drew its stored copy of the tab at the top, then the real page
# came back to where the reader was. Pages with tabs are never previewed now: the page never leaves its place.
class OrganizerTabsNoShakeTest < ApplicationSystemTestCase
  teardown { page.driver.browser.manage.window.resize_to(1280, 960) } # back to the size the other tests expect

  setup do
    page.driver.browser.manage.window.resize_to(1440, 900)
    sign_in_as users(:organizer_user)
  end

  test "going round a league's tabs twice never moves the page" do
    league = LeagueBuilder.build(players: 30, organizer: users(:organizer_user).event_organizer)
    visit organizer_league_path(league)
    assert_tabs_stay_put(4)
  end

  test "going round a tournament's tabs twice never moves the page" do
    tournament = TournamentBuilder.build(players: 30, organizer: event_organizers(:standard_organizer))
    visit organizer_tournament_path(tournament)
    assert_tabs_stay_put(3)
  end

  private

  def assert_tabs_stay_put(count)
    tabs = all("nav.tabs a").first(count).map(&:text)
    watch_scroll_from(120)
    2.times { tabs.each { |tab| open_tab(tab) } }
    sleep 0.3
    assert_equal [], page.evaluate_script("window.__seen.filter((y) => y !== 120)"), "the page left its place"
  end

  def watch_scroll_from(top)
    page.execute_script("window.scrollTo(0, #{top}); window.__seen = [];" \
                        "addEventListener('scroll', () => window.__seen.push(Math.round(scrollY)), { passive: true })")
  end

  def open_tab(tab)
    find("nav.tabs a", text: tab, match: :first).click
    assert_selector "nav.tabs a[aria-current=page]", text: tab
  end
end
