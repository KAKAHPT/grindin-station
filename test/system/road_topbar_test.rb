# frozen_string_literal: true

require "application_system_test_case"

# The Road to Euro in the top bar (owner's option A, 2026-12-16; spec "Top bar"). With road on and euro off a plain
# "Road to Euro" link stands where the Euro link would be; with both on one entry "Euro" whose two pages open in a
# small glass menu from 1280 px (mouse, keyboard or a tap) and are two ordinary lines in the drawer below; with only
# euro on the bar is as it was.
class RoadTopbarTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  GROUP = "[data-topbar-euro-group]"
  LABEL = "#{GROUP} .topbar-group-label".freeze
  ROAD_ITEM = "#{GROUP} a[data-topbar-road]".freeze

  # Colour, size, weight, padding, gap, height, ground, icon colour and size of a drawer line.
  LOOK = <<~JS
    ((a) => {
      const s = getComputedStyle(a); const i = getComputedStyle(a.querySelector("svg"));
      return [s.color, s.fontSize, s.fontWeight, s.padding, s.gap, s.minHeight, s.backgroundColor, i.color, i.width]
        .join(" | ");
    })(document.querySelector(arguments[0]))
  JS

  # The menu sits under its label, inside the screen, close to the bar.
  PLACE = <<~JS.freeze
    (() => {
      const sub = document.querySelector("#{GROUP} .topbar-sub-card").getBoundingClientRect();
      const bar = document.querySelector(".topbar").getBoundingClientRect();
      const label = document.querySelector("#{LABEL}").getBoundingClientRect();
      return { below: sub.top >= label.bottom, right: sub.right <= innerWidth, left: sub.left >= 0,
               near: sub.top < bar.bottom + 20 };
    })()
  JS

  teardown do
    Features.settings = nil
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  def modules(**switches) = Features.settings = Features.settings.merge(switches)

  def computer
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: 1440, height: 900, deviceScaleFactor: 1, mobile: false)
  end

  def open_drawer(path)
    use_phone_viewport(width: 390)
    visit path
    find(".topbar-burger").click
    assert_selector ".topbar-panel[data-open='true']"
    # Measured only once it has slid in (0.22 s): a measure taken mid-slide put the lines 50 px apart.
    page.document.synchronize do
      slid = page.evaluate_script("getComputedStyle(document.querySelector('.topbar-panel')).transform") == "none"
      raise Capybara::ExpectationNotMet, "the drawer is still sliding" unless slid
    end
  end

  def no_sideways_scroll
    assert_operator page.evaluate_script("document.documentElement.scrollWidth - innerWidth"), :<=, 0
  end

  def look(selector) = page.evaluate_script(LOOK.sub("arguments[0]", selector.to_json))

  # A finger's press and click (Selenium's own pointer is a mouse).
  def tap_on(selector)
    page.execute_script(<<~JS, selector)
      const target = document.querySelector(arguments[0]);
      for (const type of ["pointerdown", "pointerup"]) {
        target.dispatchEvent(new PointerEvent(type, { bubbles: true, cancelable: true, pointerType: "touch" }));
      }
      target.click();
    JS
  end

  test "road on, euro off: a plain Road to Euro link where the Euro link would be" do
    modules(road: true, euro: false)
    computer
    visit events_path
    assert_selector ".topbar-links a[data-topbar-road][href^='#{road_path}']", text: "Road to Euro", visible: :visible
    assert_no_selector "#{GROUP}, .topbar-links a[href^='/euro']", visible: :all
    assert_no_selector ".topbar-links a[data-topbar-road].on"
    visit road_path
    assert_selector ".topbar-links a[data-topbar-road].on[aria-current='page']"

    open_drawer(road_path)
    line = find(".topbar-links a[data-topbar-road]", visible: :visible)
    assert_selector ".topbar-links a[data-topbar-road].on svg use[href$='#ticket']", visible: :all
    assert_operator line.native.rect.height, :>=, 40
    no_sideways_scroll
  end

  test "both on: one Euro entry whose two pages open under it with the mouse or the keyboard" do
    modules(road: true, euro: true)
    computer
    visit events_path
    label = find(LABEL, text: "Euro")
    assert_no_selector ".topbar-links > a[href^='/euro'], .topbar-links > a[data-topbar-road]", visible: :all
    assert_no_selector ROAD_ITEM, visible: :visible
    assert_no_selector "#{GROUP}.on"

    label.hover
    assert_selector "#{GROUP} a[data-topbar-euro][href^='/euro']", visible: :visible
    assert_selector "#{ROAD_ITEM}[href^='#{road_path}']", text: "Road to Euro", visible: :visible
    place = page.evaluate_script(PLACE)
    assert place.values.all?, "the menu is not under its label: #{place}"
    find("main", match: :first).hover
    assert_no_selector ROAD_ITEM, visible: :visible

    page.execute_script("document.querySelector(arguments[0]).focus()", LABEL)
    assert_selector ROAD_ITEM, visible: :visible
    find("body").send_keys(:escape)
    assert_no_selector ROAD_ITEM, visible: :visible
  end

  # CI's Chrome on Linux has no mouse and says so ((hover: none)); so does a touch laptop in tablet mode with a mouse
  # plugged in. The mouse passing over the label still opens the menu there, and leaving it still closes it.
  test "both on: the mouse opens the Euro entry even where the browser says it cannot hover" do
    modules(road: true, euro: true)
    computer
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
    visit events_path
    assert_equal false, page.evaluate_script("matchMedia('(hover: hover)').matches")
    find(LABEL, text: "Euro").hover
    assert_selector "#{GROUP} a[data-topbar-euro][href^='/euro']", visible: :visible
    assert_selector ROAD_ITEM, visible: :visible
    find("main", match: :first).hover
    assert_no_selector ROAD_ITEM, visible: :visible
  end

  test "both on: a tap opens the Euro entry and a tap elsewhere closes it" do
    modules(road: true, euro: true)
    computer
    visit events_path
    tap_on(LABEL)
    assert_selector "#{GROUP}[data-open]"
    assert_selector ROAD_ITEM, visible: :visible
    assert_equal "true", find(LABEL)["aria-expanded"]
    tap_on("main")
    assert_no_selector "#{GROUP}[data-open]"
    assert_no_selector ROAD_ITEM, visible: :visible
    assert_equal "false", find(LABEL)["aria-expanded"]
  end

  test "both on: the entry is marked on the Euro pages and the Road page" do
    modules(road: true, euro: true)
    computer
    [road_path, euro_path].each do |path|
      visit path
      assert_selector "#{GROUP}.on"
    end
    visit road_path
    assert_selector "#{ROAD_ITEM}.on", visible: :all
    assert_no_selector "#{GROUP} a[data-topbar-euro].on", visible: :all
  end

  test "both on: in the drawer the two pages are two ordinary lines" do
    modules(road: true, euro: true)
    open_drawer(road_path)
    assert_no_selector LABEL, visible: :visible
    euro = find("a[data-topbar-euro]", visible: :visible)
    road = find("a[data-topbar-road].on", visible: :visible)
    events = find(".topbar-links a[href^='#{events_path}']", visible: :visible)
    assert_in_delta events.native.rect.height, road.native.rect.height, 1
    assert_in_delta events.native.rect.x, euro.native.rect.x, 1
    assert_operator road.native.rect.y, :>, euro.native.rect.y
    assert_no_selector "a[data-topbar-euro].on", visible: :all
    assert_equal look(".topbar-links > a[href^='#{events_path}']"), look("a[data-topbar-euro]")
    road_look = look("a[data-topbar-road]")
    no_sideways_scroll

    visit events_path
    find(".topbar-burger").click
    assert_equal look(".topbar-links > a.on"), road_look, "the open Road line is not drawn as an open line"
  end

  test "euro on, road off: the bar is as it was" do
    modules(road: false, euro: true)
    computer
    visit events_path
    assert_selector ".topbar-links > a[href^='/euro']", text: I18n.t("topbar.euro"), visible: :visible
    assert_no_selector "#{GROUP}, [data-topbar-road], [data-topbar-euro]", visible: :all

    open_drawer(euro_path)
    assert_selector ".topbar-links > a.on[href^='/euro']", visible: :visible
    assert_no_selector "[data-topbar-road]", visible: :all
  end
end
