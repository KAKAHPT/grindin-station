# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-15: in Organizer mode a page picked from the Menu bar opened where the page was, the bar
# half way down. Like the event pages, it opens with the banner out of sight and the page starting at the Menu bar
# held under the top bar. The Overview, the desk's own page with the banner's Actions, opens at its top. Computers
# are unchanged.
class OrganizerMenuJumpTest < ApplicationSystemTestCase
  LANDING = <<~JS
    (() => {
      const bar = document.querySelector(".lg-tabs");
      const hero = document.querySelector("[data-hero-menu]");
      return { y: window.scrollY, bar: bar.getBoundingClientRect().top, held: parseFloat(getComputedStyle(bar).top),
               hero: hero ? hero.getBoundingClientRect().bottom : null, stuck: bar.hasAttribute("data-stuck") };
    })()
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 24, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
  end

  def pick(label)
    find("[data-tabs-drawer-open]").click
    assert_selector ".tabs-drawer[data-open=true]"
    within(".tabs-drawer") { click_link label }
    assert_selector "[data-tabs-drawer-here]", text: label
  end

  def assert_starts_at_menu_bar
    Timeout.timeout(3) { sleep 0.05 until page.evaluate_script(LANDING)["stuck"] }
    landing = page.evaluate_script(LANDING)
    assert_in_delta landing["held"], landing["bar"], 1.5, "the Menu bar sits held under the top bar (#{landing})"
    assert_operator landing["hero"], :<=, landing["held"], "the banner is out of sight (#{landing})"
  end

  test "on a phone a tournament desk page picked from the Menu bar opens at the Menu bar" do
    use_phone_viewport(width: 390, height: 844)
    visit organizer_tournament_path(@tournament)
    pick(I18n.t("organizer.shell.tabs.roster"))
    assert_starts_at_menu_bar
    pick(I18n.t("organizer.shell.tabs.staff"))
    assert_starts_at_menu_bar
  end

  test "on a phone a league desk tab picked from the Menu bar opens at the Menu bar" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    use_phone_viewport(width: 390, height: 844)
    visit organizer_league_path(league)
    pick(I18n.t("league_desk.tabs.players"))
    assert_starts_at_menu_bar
  end

  test "on a phone the Overview opens at its top" do
    use_phone_viewport(width: 390, height: 844)
    visit organizer_tournament_staff_index_path(@tournament)
    pick(I18n.t("organizer.shell.tabs.overview"))
    assert_equal 0, page.evaluate_script("window.scrollY")
  end

  test "on a computer the tabs open the page at its top" do
    visit organizer_tournament_path(@tournament)
    click_link I18n.t("organizer.shell.tabs.roster")
    assert_selector "nav.tabs a[aria-current=page]", text: I18n.t("organizer.shell.tabs.roster")
    assert_equal 0, page.evaluate_script("window.scrollY")
  end
end
