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

  # Owner, 2026-12-05: the menu a lighter grey that lets the page show through it, and a lighter shade beside it.
  test "on a phone the tabs menu is a see-through grey" do
    use_phone_viewport
    visit league_path(@league, tab: "tables")
    find("[data-tabs-drawer-open]").click
    assert_selector ".tabs-drawer[data-open=true]"

    look = page.evaluate_script(<<~JS)
      (() => {
        const rgba = (el) => getComputedStyle(el).backgroundColor.match(/[\\d.]+/g).map(Number);
        const drawer = document.querySelector(".tabs-drawer");
        return { drawer: rgba(drawer), shade: rgba(document.querySelector(".tabs-drawer-shade")),
                 blur: getComputedStyle(drawer).backdropFilter };
      })()
    JS
    red, green, blue, alpha = look["drawer"]
    assert_operator red + green + blue, :>=, 160, "the menu is not grey enough"
    assert_includes 0.3..0.5, alpha, "the menu does not let the page show through"
    assert_operator look["blur"][/blur\(([\d.]+)px\)/, 1].to_f, :<=, 6, "the page behind is blurred away"
    assert_operator look["shade"][3], :<=, 0.35, "the shade beside the menu is too dark"
  end

  test "on a wide screen the folder tabs stay and the menu button is hidden" do
    visit league_path(@league, tab: "tables")
    assert_selector "nav.tabs a", text: I18n.t("leagues.tabs.standings")
    assert_no_selector "[data-tabs-drawer-open]"
  end
end
