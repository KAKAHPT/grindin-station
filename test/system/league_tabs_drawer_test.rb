# frozen_string_literal: true

require "application_system_test_case"

# On a phone the league's tabs fold into one button reading Menu, the open tab's name beside it; it opens them as
# a menu from the left.
class LeagueTabsDrawerTest < ApplicationSystemTestCase
  setup do
    @league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
  end

  test "on a phone the tabs open as a menu from the left and lead to the chosen tab" do
    use_phone_viewport
    visit league_path(@league, tab: "tables")
    assert_no_selector "nav.tabs a", text: I18n.t("leagues.tabs.standings")
    assert_selector "[data-tabs-drawer-here]", text: I18n.t("leagues.tabs.tables")
    # Owner, 2026-12-15 (option E1): the button carries the open tab's name, and Menu only for screen readers.
    label = "#{I18n.t('topbar.tabs_menu')}: #{I18n.t('leagues.tabs.tables')}"
    assert_selector "[data-tabs-drawer-open][aria-label='#{label}'] [data-tabs-drawer-here]",
                    text: I18n.t("leagues.tabs.tables")

    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer") do
      assert_selector "a[aria-current=page]", text: I18n.t("leagues.tabs.tables")
      click_link I18n.t("leagues.tabs.standings")
    end
    assert_selector "[data-tab-page=standings]"
    assert_selector "[data-tabs-drawer-here]", text: I18n.t("leagues.tabs.standings")
    assert_no_selector ".tabs-drawer[data-open=true]"
  end

  # Owner, 2026-12-05: the menu a lighter grey that lets the page show through it, and a lighter shade beside it.
  # New look (owner, 2026-12-12): the menu was too light beside the new dark glass boxes, so it is the same dark glass
  # as the circuit's player panel, a little see-through, blurred behind.
  test "on a phone the tabs menu is a dark glass" do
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
    assert_equal [24, 27, 31, 0.92], look["drawer"], "the menu is the new dark glass"
    assert_equal "blur(14px)", look["blur"]
    assert_operator look["shade"][3], :<=, 0.35, "the shade beside the menu is too dark"
  end

  # Owner, 2026-12-07: on a computer the league's tabs are the tournaments' row under the header, its page straight
  # on the background (no folder box), in the tournaments' column width; phones keep the menu button.
  test "on a wide screen the tabs are the tournaments' row under the header and the menu button is hidden" do
    visit league_path(@league, tab: "tables")
    assert_no_selector "nav.tabs a", text: I18n.t("leagues.tabs.standings")
    assert_no_selector "[data-tabs-drawer-open]"
    within("nav.event-tabs[data-league-tab-row]") do
      assert_selector "a.on[aria-current=page]", text: I18n.t("leagues.tabs.tables")
      click_link I18n.t("leagues.tabs.standings")
    end
    assert_selector "[data-tab-page=standings]"
    assert_selector "nav.event-tabs a.on", text: I18n.t("leagues.tabs.standings")
    assert_equal "rgba(0, 0, 0, 0)", background_of("[data-tab-page]")
  end

  # Owner, 2026-12-07: on a computer the note over Sign in (the count since 2026-12-24) and the Waiting for players
  # title in white bold.
  test "on a wide screen the count and the waiting title are white bold" do
    visit league_path(@league, tab: "tables")
    looks = page.evaluate_script(<<~JS)
      ["[data-counters] b", "[data-waiting-title]"].map((css) => {
        const s = getComputedStyle(document.querySelector(css)); return [s.color, Number(s.fontWeight) >= 700] })
    JS
    assert_equal [["rgb(238, 240, 242)", true], ["rgb(255, 255, 255)", true]], looks
    assert_equal "rgba(0, 0, 0, 0)", background_of("[data-league-registration]")
  end

  test "on a phone the tournaments' row of tabs is hidden" do
    use_phone_viewport
    visit league_path(@league, tab: "tables")
    assert_no_selector "nav.event-tabs a", text: I18n.t("leagues.tabs.standings")
  end

  private

  def background_of(css)
    page.evaluate_script("getComputedStyle(document.querySelector(#{css.to_json})).backgroundColor")
  end
end
