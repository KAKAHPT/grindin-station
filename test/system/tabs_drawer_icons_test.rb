# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05: every line of the phone tabs menu (events and leagues, public and Organizer mode) starts with an
# icon, so the tabs stand out.
class TabsDrawerIconsTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    use_phone_viewport
  end

  test "the public event's tabs have icons" do
    visit play_event_path(@tournament.slug)
    assert_icons "play.nav", event: "house", pairings: "swap", standings: "ranking"
  end

  test "the public league's tabs have icons" do
    visit league_path(@league)
    assert_icons "leagues.tabs", about: "info", tables: "users-three", standings: "ranking", feed: "newspaper"
  end

  test "an event's tabs in Organizer mode have icons" do
    sign_in_as users(:organizer_user)
    visit organizer_tournament_path(@tournament)
    assert_icons "organizer.shell.tabs", overview: "house", roster: "user-list", judge: "gavel", settings: "gear"
  end

  test "a league's desk tabs in Organizer mode have icons" do
    sign_in_as users(:organizer_user)
    visit organizer_league_path(@league)
    assert_icons "league_desk.tabs", tables: "users-three", players: "user-list", details: "info", edit: "pencil"
  end

  private

  # Opens the menu, checks that every line has an icon and that the named tabs have the expected ones.
  def assert_icons(scope, expected)
    icons = drawer_icons
    assert icons.any?
    icons.each { |label, name| assert name, "#{label} has an icon" }
    found = icons.to_h { |label, name| [label.sub(/\s*\d+\z/, ""), name] }
    expected.each { |key, name| assert_equal name, found[I18n.t("#{scope}.#{key}")], "#{key}'s icon" }
  end

  # [label, icon name or nil] for each line of the opened menu.
  def drawer_icons
    find("[data-tabs-drawer-open]").click
    assert_selector ".tabs-drawer[data-open=true]"
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".tabs-drawer-links > a, .tabs-drawer-links > span")].map((line) => {
        const use = line.querySelector("svg.tab-icon use");
        return [line.textContent.trim(), use ? use.getAttribute("href").split("#")[1] : null];
      })
    JS
  end
end
