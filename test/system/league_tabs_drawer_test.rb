# frozen_string_literal: true

require "application_system_test_case"

# On a phone the league's tabs fold into one button with the open tab's name; it opens them as a menu from the left.
class LeagueTabsDrawerTest < ApplicationSystemTestCase
  setup do
    @league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
  end

  test "on a phone the tabs open as a menu from the left and lead to the chosen tab" do
    use_phone_viewport
    visit league_path(@league, tab: "tables")
    assert_no_selector "nav.tabs a", text: I18n.t("leagues.tabs.standings")
    assert_selector "[data-tabs-drawer-open]", text: I18n.t("leagues.tabs.tables")

    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer") do
      assert_selector "a[aria-current=page]", text: I18n.t("leagues.tabs.tables")
      click_link I18n.t("leagues.tabs.standings")
    end
    assert_selector "[data-tab-page=standings]"
    assert_selector "[data-tabs-drawer-open]", text: I18n.t("leagues.tabs.standings")
    assert_no_selector ".tabs-drawer[data-open=true]"
  end

  test "on a wide screen the folder tabs stay and the menu button is hidden" do
    visit league_path(@league, tab: "tables")
    assert_selector "nav.tabs a", text: I18n.t("leagues.tabs.standings")
    assert_no_selector "[data-tabs-drawer-open]"
  end
end
