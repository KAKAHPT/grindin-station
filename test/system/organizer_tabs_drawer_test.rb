# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode on a phone (owner, 2026-12-05): an event's tabs fold into one button with the open tab's name that
# opens them as a menu from the left, as on the public event pages and the leagues; wide screens keep the tabs.
class OrganizerTabsDrawerTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
  end

  test "on a phone a tournament's tabs open as a menu from the left and lead to the chosen tab" do
    use_phone_viewport
    visit organizer_tournament_path(@tournament)
    assert_no_selector "nav.tabs a", text: I18n.t("organizer.shell.tabs.roster")
    assert_selector "[data-tabs-drawer-open]", text: I18n.t("organizer.shell.tabs.overview")

    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer") do
      assert_selector "a[aria-current=page]", text: I18n.t("organizer.shell.tabs.overview")
      click_link I18n.t("organizer.shell.tabs.roster")
    end
    assert_selector "[data-tabs-drawer-open]", text: I18n.t("organizer.shell.tabs.roster")
    assert_no_selector ".tabs-drawer[data-open=true]"
  end

  test "on a phone a league's desk tabs fold into the same menu" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    use_phone_viewport
    visit organizer_league_path(league)
    assert_selector "[data-tabs-drawer-open]"
    assert_no_selector "nav.tabs a", visible: :visible
  end

  test "on a wide screen the tournament's folder tabs stay and the menu button is hidden" do
    visit organizer_tournament_path(@tournament)
    assert_selector "nav.tabs a", text: I18n.t("organizer.shell.tabs.roster")
    assert_no_selector "[data-tabs-drawer-open]"
  end
end
