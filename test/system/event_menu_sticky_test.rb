# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-13 (option "A + C"): on a phone, inside a tournament or a league, the event's Menu bar follows the
# page down, held under the top bar, and the top bar's site menu starts with the event's pages. Players tapped the
# top button by mistake and left the event.
class EventMenuStickyTest < ApplicationSystemTestCase
  TOPBAR = 57

  setup do
    @tournament = TournamentBuilder.build(players: 24, organizer: event_organizers(:standard_organizer))
    @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.hour.ago)
  end

  def bar_top(selector) = page.evaluate_script("document.querySelector('#{selector}').getBoundingClientRect().top")
  def scroll_to_y(offset) = execute_script("window.scrollTo(0, #{offset})")
  def wait_until(&block) = Timeout.timeout(2) { sleep 0.05 until yield }

  # A little past the bar's own place (a short page lets the bar go with the page's end, as the footer comes).
  def scroll_past(selector)
    place = page.evaluate_script("document.querySelector('#{selector}').getBoundingClientRect().top + window.scrollY")
    scroll_to_y(place.floor - TOPBAR + 120)
  end

  def assert_no_sideways_scroll
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=,
                    page.evaluate_script("document.documentElement.clientWidth")
  end

  test "on a phone the tournament's Menu bar stays under the top bar while the page goes down" do
    use_phone_viewport
    visit play_standings_path(@tournament.slug)
    bar = "[data-play-nav-drawer]"
    start = bar_top(bar)
    assert_operator start, :>, TOPBAR + 40
    assert_no_selector "#{bar}[data-stuck]"

    scroll_to_y(900)
    assert_selector "#{bar}[data-stuck]"
    assert_in_delta TOPBAR + 8, bar_top("#{bar} .tabs-drawer-bar"), 1.5
    # Its glass band covers the page passing under it, edge to edge, without a sideways scroll.
    band = -> { page.evaluate_script("getComputedStyle(document.querySelector('#{bar}'), '::before').opacity") }
    wait_until { band.call == "1" }
    assert_match(/rgba?\(27, 30, 34/,
                 page.evaluate_script("getComputedStyle(document.querySelector('#{bar}'), '::before').backgroundColor"))
    assert_no_sideways_scroll

    scroll_to_y(0)
    assert_no_selector "#{bar}[data-stuck]"
  end

  test "on a phone the held Menu bar opens over everything and leads to the chosen page" do
    use_phone_viewport
    visit play_standings_path(@tournament.slug)
    scroll_to_y(900)
    assert_selector "[data-play-nav-drawer][data-stuck]"
    find("[data-tabs-drawer-open]").click
    assert_selector ".tabs-drawer[data-open=true]"
    wait_until { page.evaluate_script("document.querySelector('.tabs-drawer').getBoundingClientRect().left") >= 0 }
    on_top = page.evaluate_script(<<~JS)
      (() => { const r = document.querySelector('.tabs-drawer').getBoundingClientRect();
               return !!document.elementFromPoint(r.left + 40, 30).closest('.tabs-drawer'); })()
    JS
    assert on_top, "the menu sits under the top bar"
    within(".tabs-drawer") { click_link I18n.t("play.nav.pairings") }
    assert_selector "[data-tabs-drawer-here]", text: I18n.t("play.nav.pairings")
  end

  test "on a phone the top bar's menu starts with the event's pages" do
    use_phone_viewport
    visit play_standings_path(@tournament.slug)
    find(".topbar-burger").click
    within("#topbar-panel") do
      assert_selector "[data-topbar-event] .topbar-sec", text: /#{I18n.t('topbar.this_event')}/i
      assert_selector "[data-topbar-event] a[aria-current=page]", text: I18n.t("play.nav.standings")
      # The event's pages come before the site's links.
      first_event = find("[data-topbar-event] a", text: I18n.t("play.nav.pairings"))
      first_site = find("nav.topbar-links:not([data-topbar-event-links]) a", match: :first)
      assert_operator first_event.rect.y, :<, first_site.rect.y
      first_event.click
    end
    assert_current_path play_pairings_path(@tournament.slug)
  end

  test "on a phone the league's Menu bar stays under the top bar too" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    use_phone_viewport(width: 390, height: 500)
    visit league_path(league, tab: "about")
    bar = "[data-league-menu-bar]"
    assert_no_selector "#{bar}[data-stuck]"
    scroll_past(bar)
    assert_selector "#{bar}[data-stuck]"
    assert_in_delta TOPBAR + 8, bar_top("#{bar} .tabs-drawer-bar"), 1.5
    assert_no_sideways_scroll

    find(".topbar-burger").click
    within("#topbar-panel [data-topbar-event]") { click_link I18n.t("leagues.tabs.standings") }
    assert_selector "[data-tab-page=standings]"
  end

  test "on a computer neither the held bar nor the event's part of the site menu shows" do
    visit play_standings_path(@tournament.slug)
    assert_no_selector "[data-play-nav-drawer]", visible: :visible
    assert_no_selector "[data-topbar-event]", visible: :visible
    assert_selector "nav.topbar-links a", text: I18n.t("topbar.events")
  end
end
