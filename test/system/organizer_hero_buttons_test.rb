# frozen_string_literal: true

require "application_system_test_case"

# The buttons on an Organizer mode tournament's and league's banner (owner's option B, 2026-12-13, without white
# buttons): the next step across the row in a brighter glass, View public page and Open clock side by side in dark
# glass under it, each with its symbol. The tournament's banner keeps three figures: the player count was a stray
# number beside the Overview's own (owner).
class OrganizerHeroButtonsTest < ApplicationSystemTestCase
  HERO_LOOK = <<~JS
    ((hero) => {
      const acts = document.querySelector(`${hero} .co-acts`);
      const buttons = [...acts.querySelectorAll("a, button")];
      const main = acts.querySelector("[data-hero-main]");
      const tiles = [...acts.querySelectorAll("a")];
      return { main: !!main,
               backgrounds: buttons.map((b) => getComputedStyle(b).backgroundColor),
               main_width: main && Math.round(main.getBoundingClientRect().width),
               row_width: Math.round(acts.getBoundingClientRect().width),
               tile_tops: tiles.map((t) => Math.round(t.getBoundingClientRect().top)),
               icons: buttons.every((b) => b.querySelector("svg")),
               figures: document.querySelectorAll(`${hero} .co-stats > div`).length };
    })(arguments[0])
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    sign_in_as(users(:organizer_user))
  end

  test "the tournament banner: next step across, the two others side by side, nothing white" do
    tournament = TournamentBuilder.build(players: 6, organizer: @organizer, state: :registration_open)
    [[390, 844], [1440, 900]].each do |width, height|
      width == 390 ? use_phone_viewport(width: width, height: height) : computer(width, height)
      visit organizer_tournament_path(tournament)

      look = hero_look("[data-tournament-hero]")
      assert_glass look, "tournament #{width}"
      assert_equal 3, look[:figures], "tournament #{width}: #{look.inspect}"
      assert_no_selector "[data-tournament-hero] dt", text: "Players"
    end
  end

  test "the league desk banner wears the same buttons" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer)
    use_phone_viewport(width: 390, height: 844)
    visit organizer_league_path(league)

    assert_glass hero_look("[data-league-desk]"), "league"
  end

  private

  def computer(width, height)
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.manage.window.resize_to(width, height)
  end

  def assert_glass(look, where)
    note = "#{where}: #{look.inspect}"
    assert look[:main], "a next step, #{note}"
    assert_not_includes look[:backgrounds], "rgb(255, 255, 255)", "no white button, #{note}"
    assert_equal look[:main_width], look[:row_width], "the next step runs across, #{note}"
    assert_equal 1, look[:tile_tops].uniq.size, "the others side by side, #{note}"
    assert look[:icons], "every button has its symbol, #{note}"
  end

  def hero_look(hero)
    page.evaluate_script(HERO_LOOK, hero).symbolize_keys
  end
end
