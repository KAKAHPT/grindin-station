# frozen_string_literal: true

require "application_system_test_case"

# Leaderboards in the top bar: Elo, Points and Teams under it, each opening its own table. On a computer in the glass
# menu (as the Euro entry); in the phone's drawer one line that opens the three in place.
class LeaderboardsMenuTest < ApplicationSystemTestCase
  GROUP = "[data-topbar-leaderboards]"
  LABEL = "#{GROUP} .topbar-group-label".freeze
  NAMES = { "elo" => "Elo Leaderboard", "points" => "Ranking Points", "teams" => "Teams Rank" }.freeze

  teardown { Features.settings = nil }

  test "a computer: the mouse opens the three, and each leads to its own table, marked once there" do
    computer
    NAMES.each do |tab, name|
      visit events_path
      assert_no_selector "#{GROUP} a", visible: :visible
      find(LABEL, text: "Leaderboards").hover
      assert_equal NAMES.values, all("#{GROUP} a", visible: :visible).map(&:text)
      click_on name

      assert_selector "h1", text: name
      assert_selector "[data-rankings-tabs] a.on[href*='tab=#{tab}']"
      assert_selector "#{GROUP}.on a.on[data-leaderboard=#{tab}][aria-current=page]", visible: :all, count: 1
      assert_selector "#{GROUP} a.on", visible: :all, count: 1
    end
  end

  test "a phone: one line that a tap opens and closes, with the three under it, tall enough for a finger" do
    [360, 390].product(%w[en pt es]).each do |width, locale|
      use_phone_viewport(width: width)
      visit events_path(locale: locale)
      find("[data-topbar] .topbar-burger").click
      label = find(LABEL, text: "Leaderboards", visible: :visible)
      drawer_open
      assert_equal line_look(".topbar-links > a:not(.on)"), line_look(LABEL), "#{width} px, #{locale}"
      assert_no_selector "#{GROUP} a", visible: :visible

      label.click
      assert_selector "#{GROUP} a", visible: :visible, count: 3
      assert_equal "true", label["aria-expanded"]
      heights = all("#{GROUP} a", visible: :visible).map { |link| link.native.rect.height }
      assert(heights.all? { |height| height >= 40 }, heights.inspect)
      label.click
      assert_no_selector "#{GROUP} a", visible: :visible
      assert_equal "false", label["aria-expanded"]
    end
  end

  test "a phone: the pick opens its own table" do
    use_phone_viewport
    visit events_path
    find("[data-topbar] .topbar-burger").click
    find(LABEL, visible: :visible).click
    find("#{GROUP} a[data-leaderboard=points]", visible: :visible).click

    assert_selector "h1", text: "Ranking Points"
  end

  test "a phone: a press on a line under the open Leaderboards opens that line" do
    use_phone_viewport
    visit events_path
    find("[data-topbar] .topbar-burger").click
    find(LABEL, visible: :visible).click
    assert_selector "#{GROUP} a", visible: :visible, count: 3
    find(".topbar-links > a[href*='/circuits']", visible: :visible).click

    assert_current_path(/circuits/)
  end

  test "without the teams module there are only two" do
    Features.settings = Features.settings.merge(teams: false)
    computer
    visit events_path
    find(LABEL).hover
    assert_equal NAMES.values.first(2), all("#{GROUP} a", visible: :visible).map(&:text)

    visit rankings_path(tab: "teams")
    assert_selector "#{GROUP} a.on[data-leaderboard=elo]", visible: :all, count: 1
  end

  private

  # Left edge, height and letters of a line of the drawer.
  # The drawer slides in: nothing is measured before it stands still.
  def drawer_open
    page.evaluate_async_script(<<~JS)
      const done = arguments[0];
      Promise.all(document.querySelector("[data-topbar]").getAnimations({ subtree: true })
        .map((move) => move.finished.catch(() => {}))).then(() => done(true));
    JS
  end

  def line_look(selector)
    page.evaluate_script(<<~JS, selector)
      (() => { const el = [...document.querySelectorAll(arguments[0])].find((one) => one.getClientRects().length);
        const box = el.getBoundingClientRect(), style = getComputedStyle(el);
        return [Math.round(box.left), Math.round(box.height), style.fontSize, style.fontWeight, style.color] })()
    JS
  end

  def computer
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: 1440, height: 900, deviceScaleFactor: 1, mobile: false)
  end
end
