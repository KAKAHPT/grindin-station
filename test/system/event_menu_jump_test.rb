# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-13: a page picked from the event's menus (the Menu bar's drawer or the top bar's "This
# event") opens with the banner out of sight, the page starting at the Menu bar held under the top bar (the menu,
# the page's name, the player's chip), whatever the page and however short it is. Not the event's own page (the
# tournament's Event, the league's About): it holds the registration, the decklist and check-in, so it opens at the
# top. Computers are unchanged.
class EventMenuJumpTest < ApplicationSystemTestCase
  TOPBAR = 57

  setup do
    @tournament = TournamentBuilder.build(players: 24, organizer: event_organizers(:standard_organizer))
    @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.hour.ago)
  end

  LANDING = <<~JS
    (() => {
      const bar = document.querySelector(".event-bar");
      const head = document.querySelector(".evhead");
      return { y: window.scrollY, bar: bar.querySelector(".tabs-drawer-bar").getBoundingClientRect().top,
               head: head.getBoundingClientRect().bottom, stuck: bar.hasAttribute("data-stuck") };
    })()
  JS

  def wait_until(&block) = Timeout.timeout(3) { sleep 0.05 until yield }

  def assert_starts_at_menu_bar
    wait_until { page.evaluate_script(LANDING)["stuck"] }
    landing = page.evaluate_script(LANDING)
    assert_in_delta TOPBAR + 8, landing["bar"], 1.5, "the Menu bar sits right under the top bar (#{landing})"
    assert_operator landing["head"], :<=, TOPBAR + 1, "the banner is out of sight (#{landing})"
  end

  def pick_from_menu_bar(label)
    find("[data-tabs-drawer-open]").click
    assert_selector ".tabs-drawer[data-open=true]"
    within(".tabs-drawer") { click_link label }
    assert_selector "[data-tabs-drawer-here]", text: label
  end

  test "on a phone a page picked from the Menu bar opens at the Menu bar" do
    use_phone_viewport(width: 390, height: 844)
    visit play_event_path(@tournament.slug)
    assert_equal 0, page.evaluate_script("window.scrollY")

    pick_from_menu_bar(I18n.t("play.nav.pairings"))
    assert_starts_at_menu_bar
    pick_from_menu_bar(I18n.t("play.nav.standings"))
    assert_starts_at_menu_bar
  end

  test "on a phone a page picked from the top bar's This event opens at the Menu bar" do
    use_phone_viewport(width: 390, height: 844)
    visit play_event_path(@tournament.slug)
    find(".topbar-burger").click
    within("#topbar-panel [data-topbar-event]") { click_link I18n.t("play.nav.standings") }
    assert_current_path play_standings_path(@tournament.slug)
    assert_starts_at_menu_bar
  end

  test "on a phone a short league tab still opens at the Menu bar" do
    league = LeagueBuilder.build(players: 3, organizer: users(:organizer_user).event_organizer)
    use_phone_viewport(width: 390, height: 844)
    visit league_path(league, tab: "about")
    pick_from_menu_bar(I18n.t("leagues.tabs.standings"))
    assert_selector "[data-tab-page=standings]"
    assert_starts_at_menu_bar
  end

  test "on a phone the event's own page picked from the menu opens at the top" do
    use_phone_viewport(width: 390, height: 844)
    visit play_standings_path(@tournament.slug)
    pick_from_menu_bar(I18n.t("play.nav.event"))
    assert_equal 0, page.evaluate_script("window.scrollY")

    league = LeagueBuilder.build(players: 3, organizer: users(:organizer_user).event_organizer)
    visit league_path(league, tab: "standings")
    pick_from_menu_bar(I18n.t("leagues.tabs.about"))
    assert_equal 0, page.evaluate_script("window.scrollY")
  end

  test "a page opened any other way starts at the top" do
    use_phone_viewport(width: 390, height: 844)
    visit play_event_path(@tournament.slug)
    pick_from_menu_bar(I18n.t("play.nav.pairings"))
    assert_starts_at_menu_bar
    visit play_standings_path(@tournament.slug)
    assert_equal 0, page.evaluate_script("window.scrollY")
  end

  test "on a computer the event's tabs leave the page at the top" do
    page.driver.browser.manage.window.resize_to(1280, 900)
    visit play_event_path(@tournament.slug)
    within("nav.event-tabs, [data-play-nav]", match: :first) { click_link I18n.t("play.nav.standings") }
    assert_current_path play_standings_path(@tournament.slug)
    assert_equal 0, page.evaluate_script("window.scrollY")
  end
end
