# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-15 (mockups public/zz-menus.html, option E1): an event's phone menu button is four gold squares, the
# open page's name and a caret (the site menu keeps its three lines), and the pages open right under it, not from
# the side. Every phone tabs menu (shared/_tabs_drawer) has this look.
# Owner on a phone, 2026-12-21 (option A): the gold tile shows the open page's own symbol (Event a house, Pairings
# the arrows, Standings the podium), the one beside it in the menu; four squares only for a tab without one.
class TabsMenuE1Test < ApplicationSystemTestCase
  GOLD = "rgb(233, 213, 140)"
  MENU_BOX = <<~JS
    (() => {
      const btn = document.querySelector("[data-tabs-drawer-open]").getBoundingClientRect();
      const menu = document.querySelector(".tabs-drawer");
      const r = menu.getBoundingClientRect();
      const on = menu.querySelector("a[aria-current=page]");
      return { gap: r.top - btn.bottom, left: r.left - btn.left, right: r.right, height: r.height,
               head: !!menu.querySelector(".tabs-drawer-head"),
               on: getComputedStyle(on).color, top: !!document.elementFromPoint(r.left + 40, r.top + 20)?.closest(".tabs-drawer") };
    })()
  JS
  BUTTON_ON_TOP = <<~JS
    (() => { const r = document.querySelector("[data-tabs-drawer-open]").getBoundingClientRect();
             return !!document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)?.closest("[data-tabs-drawer-open]"); })()
  JS

  test "on a phone the event's menu button is the page's symbol in gold, the page's name and a caret" do
    visit_event_on_phone
    button = find("[data-play-nav-drawer] [data-tabs-drawer-open]")
    assert_equal "#{I18n.t('topbar.tabs_menu')}: #{I18n.t('play.nav.event')}", button["aria-label"]
    button.assert_selector "[data-tabs-drawer-here]", text: I18n.t("play.nav.event")
    button.assert_selector ".tabs-drawer-tile svg use[href$='#house']", visible: :all
    button.assert_selector "svg.tabs-drawer-caret", visible: :all
    assert_equal GOLD, page.evaluate_script("getComputedStyle(document.querySelector('.tabs-drawer-tile')).color")
    assert_no_selector "[data-play-nav-drawer] [data-tabs-drawer-open] svg use[href$='#list']", visible: :all
    { play_pairings_path(@slug) => "swap", play_standings_path(@slug) => "ranking" }.each do |path, symbol|
      visit path
      assert_selector "[data-tabs-drawer-open] .tabs-drawer-tile svg use[href$='##{symbol}']", visible: :all
    end
  end

  test "on a phone the event's pages open right under the button, the open one in gold" do
    visit_event_on_phone
    find("[data-tabs-drawer-open]").click
    assert_selector ".tabs-drawer[data-open=true]"
    wait_until { page.evaluate_script("getComputedStyle(document.querySelector('.tabs-drawer')).opacity") == "1" }
    box = page.evaluate_script(MENU_BOX)
    assert_operator box["gap"], :>=, 4
    assert_operator box["gap"], :<=, 16, "the menu opens right under the button"
    assert_in_delta 0, box["left"], 8
    assert_operator box["right"], :<=, page.evaluate_script("window.innerWidth")
    assert_operator box["height"], :<, page.evaluate_script("window.innerHeight") / 2, "a short list, not a side panel"
    assert_not box["head"], "no heading: a short list"
    assert_equal GOLD, box["on"]
    assert box["top"], "nothing is painted over the menu"
    assert page.evaluate_script(BUTTON_ON_TOP), "the button stays over the shade"

    within(".tabs-drawer") { click_link I18n.t("play.nav.pairings") }
    assert_selector "[data-tabs-drawer-here]", text: I18n.t("play.nav.pairings")
  end

  private

  def wait_until = Timeout.timeout(3) { sleep 0.05 until yield }

  def visit_event_on_phone
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    use_phone_viewport
    @slug = tournament.slug
    visit play_event_path(@slug)
  end
end
