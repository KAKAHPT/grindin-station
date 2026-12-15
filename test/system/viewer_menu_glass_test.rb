# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-15 (mockups public/zz-menus.html, option C): the viewer's menu is two glass cards (their own pages;
# then Organizer mode, Admin…) and Log out a small button of its own under them; only the line under the mouse lights
# up, the open page is not marked.
class ViewerMenuGlassTest < ApplicationSystemTestCase
  GLASS = "rgba(28, 31, 35, 0.86)"
  MENU_LOOK = <<~JS
    (() => {
      const groups = [...document.querySelectorAll(".topbar-me-group")].map((g) => {
        const s = getComputedStyle(g), r = g.getBoundingClientRect();
        return { bg: s.backgroundColor, blur: s.backdropFilter, border: s.borderTopColor, bottom: r.bottom, right: r.right,
                 width: r.width, top: r.top, links: [...g.querySelectorAll("a")].map((a) => a.textContent.trim()) };
      });
      const out = document.querySelector(".topbar-me-out").getBoundingClientRect();
      const on = document.querySelector(".topbar-me-group a.on");
      const plain = document.querySelector(".topbar-me-group a:not(.on)");
      const tone = (a) => [getComputedStyle(a).color, getComputedStyle(a).backgroundColor];
      return { groups, gap: groups.length > 1 ? groups[1].top - groups[0].bottom : 0,
               out: { top: out.top, right: out.right, width: out.width }, on: tone(on), plain: tone(plain) };
    })()
  JS

  test "the viewer's menu is two glass cards and Log out on its own, on a computer" do
    sign_in_as(users(:organizer_user))
    visit organizer_root_path
    find("[data-user-menu] .topbar-me-trigger").hover
    assert_selector "[data-user-menu-panel] .topbar-me-group", count: 2, visible: :visible
    look = menu_look

    look["groups"].each do |group|
      assert_equal GLASS, group["bg"]
      assert_equal "blur(14px)", group["blur"]
      assert_equal "rgba(255, 255, 255, 0.12)", group["border"]
    end
    assert_equal [I18n.t("topbar.my_events"), I18n.t("topbar.my_decks"), I18n.t("accounts.nav")],
                 look["groups"].first["links"].last(3)
    assert_includes look["groups"].last["links"], I18n.t("topbar.organizer_mode")
    assert_operator look["gap"], :>=, 6, "the two cards stand apart"
    assert_operator look["out"]["top"], :>=, look["groups"].last["bottom"] + 6, "Log out sits under the cards"
    assert_in_delta look["groups"].last["right"], look["out"]["right"], 1, "Log out at the cards' right edge"
    assert_operator look["out"]["width"], :<, look["groups"].last["width"] / 2, "Log out is a small button"
    assert_equal look["plain"], look["on"], "the open page (Organizer mode) is not lit"
  end

  test "only the line under the mouse lights up" do
    sign_in_as(users(:organizer_user))
    visit events_path
    find("[data-user-menu] .topbar-me-trigger").hover
    line = find("[data-user-menu-panel] a", text: I18n.t("accounts.nav"))
    assert_equal "rgba(0, 0, 0, 0)", line.evaluate_script("getComputedStyle(this).backgroundColor")
    line.hover
    assert_equal "rgba(255, 255, 255, 0.08)", line.evaluate_script("getComputedStyle(this).backgroundColor")
  end

  test "on a computer a click outside closes it and the mouse over the picture opens it again" do
    sign_in_as(users(:organizer_user))
    visit events_path
    trigger = find("[data-user-menu] .topbar-me-trigger")
    trigger.hover
    assert_selector "[data-user-menu-panel]", visible: :visible
    find("h1, h2", match: :first).click
    assert_no_selector "[data-user-menu-panel]", visible: :visible
    trigger.hover
    assert_selector "[data-user-menu-panel]", visible: :visible
  end

  test "a player without Organizer mode or Admin has one card, and the phone menu stays on the screen" do
    sign_in_as(users(:player_one))
    use_phone_viewport(width: 375, height: 812)
    visit events_path
    find("[data-user-menu] .topbar-me-trigger").click
    assert_selector "[data-user-menu-panel] .topbar-me-group", count: 1, visible: :visible
    assert_selector "[data-user-menu-panel] .topbar-me-foot a.topbar-me-out", visible: :visible
    right = page.evaluate_script("document.querySelector('.topbar-me-card').getBoundingClientRect().right")
    assert_operator right, :<=, 375
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end

  private

  def menu_look = page.evaluate_script(MENU_LOOK)
end
