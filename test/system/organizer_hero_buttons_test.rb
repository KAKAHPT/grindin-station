# frozen_string_literal: true

require "application_system_test_case"

# The buttons on an Organizer mode tournament's and league's banner (owner, 2026-12-13): one Actions button that opens
# the options (his pick of "the step and the three dots", but with a button that says Actions): the next step first,
# then View public page and Open clock, each with its symbol, nothing white. The menu closes on a tap outside,
# Escape or a pick. The tournament's banner keeps three figures: the player count was a stray number beside the
# Overview's own (owner).
class OrganizerHeroButtonsTest < ApplicationSystemTestCase
  MENU_LOOK = <<~JS
    ((hero) => {
      const menu = document.querySelector(`${hero} [data-hero-menu]`);
      const panel = menu.querySelector("[role=menu]");
      const items = [...panel.querySelectorAll("a, button")];
      const rect = panel.getBoundingClientRect();
      const first = items[items.length - 1].getBoundingClientRect();
      const hit = document.elementFromPoint(first.left + first.width / 2, first.top + first.height / 2);
      return { backgrounds: [menu.querySelector("summary"), ...items].map((b) => getComputedStyle(b).backgroundColor),
               main_first: items[0].closest("[data-hero-main]") !== null,
               icons: items.every((b) => b.querySelector("svg")),
               inside: rect.left >= 0 && rect.right <= window.innerWidth,
               on_top: panel.contains(hit),
               figures: document.querySelectorAll(`${hero} .co-stats > div`).length };
    })(arguments[0])
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    sign_in_as(users(:organizer_user))
  end

  test "the tournament banner: one Actions button, its menu with the next step first, nothing white" do
    tournament = TournamentBuilder.build(players: 6, organizer: @organizer, state: :registration_open)
    [[390, 844], [1440, 900]].each do |width, height|
      width == 390 ? use_phone_viewport(width: width, height: height) : computer(width, height)
      visit organizer_tournament_path(tournament)

      assert_selector "[data-tournament-hero] [data-hero-menu] summary", text: "Actions"
      assert_no_selector "[data-tournament-hero] [data-hero-main]", visible: :visible
      find("[data-tournament-hero] [data-hero-menu] summary").click
      assert_selector "[data-tournament-hero] [data-hero-main]", visible: :visible
      assert_selector "[data-tournament-hero] [role=menu] a", text: "View public page"
      assert_selector "[data-tournament-hero] [role=menu] [data-open-clock]", text: "Open clock"

      look = menu_look("[data-tournament-hero]")
      assert_menu look, "tournament #{width}"
      assert_equal 3, look[:figures], "tournament #{width}: #{look.inspect}"
      assert_no_selector "[data-tournament-hero] dt", text: "Players"

      find("body").send_keys(:escape)
      assert_no_selector "[data-tournament-hero] [role=menu]", visible: :visible
    end
  end

  test "a tap outside closes the menu" do
    tournament = TournamentBuilder.build(players: 6, organizer: @organizer, state: :registration_open)
    use_phone_viewport(width: 390, height: 844)
    visit organizer_tournament_path(tournament)

    find("[data-hero-menu] summary").click
    assert_selector "[data-hero-menu] [role=menu]", visible: :visible
    find(".co-title").click
    assert_no_selector "[data-hero-menu] [role=menu]", visible: :visible
  end

  test "the league desk banner wears the same Actions button" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer)
    use_phone_viewport(width: 390, height: 844)
    visit organizer_league_path(league)

    find("[data-league-desk] [data-hero-menu] summary", text: "Actions").click
    assert_selector "[data-league-desk] form[data-hero-main][data-league-step]", visible: :visible
    assert_menu menu_look("[data-league-desk]"), "league"
  end

  private

  def computer(width, height)
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.manage.window.resize_to(width, height)
  end

  def assert_menu(look, where)
    note = "#{where}: #{look.inspect}"
    assert_not_includes look[:backgrounds], "rgb(255, 255, 255)", "no white button, #{note}"
    assert look[:main_first], "the next step first, #{note}"
    assert look[:icons], "every option has its symbol, #{note}"
    assert look[:inside], "the menu stays on the screen, #{note}"
    assert look[:on_top], "nothing covers the menu, #{note}"
  end

  def menu_look(hero)
    page.evaluate_script(MENU_LOOK, hero).symbolize_keys
  end
end
