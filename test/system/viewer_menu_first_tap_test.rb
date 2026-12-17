# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-17: a light tap on the picture almost never opened the menu at the first try; a second tap
# (or a slower press) did. Safari puts :hover on what a finger touches before it sends the press, and the menu showed
# on :hover, so the press found the menu "already open" and closed it; the click of a quick tap came within 600 ms and
# was ignored. A finger's press now goes by the menu's own open mark, never by a hover the touch itself gave, and on a
# screen that cannot hover the menu never shows on :hover at all.
class ViewerMenuFirstTapTest < ApplicationSystemTestCase
  PANEL = "[data-user-menu-panel]"
  TRIGGER = "[data-user-menu] .topbar-me-trigger"
  CENTRE = "(r => [r.left + r.width / 2, r.top + r.height / 2])(this.getBoundingClientRect())"

  setup do
    use_phone_viewport
    sign_in_as users(:organizer_user)
    visit events_path
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false) if @touch_screen
    if @forced
      page.driver.browser.execute_cdp("CSS.disable")
      page.driver.browser.execute_cdp("DOM.disable")
    end
  end

  test "a quick tap opens the menu at the first try although Safari gave the picture :hover before the press" do
    x, y = find(TRIGGER).evaluate_script(CENTRE)
    force_hover("[data-user-menu]") # Safari: :hover at touch-down, with no mouse
    press(x, y)
    page.execute_script("document.querySelector(arguments[0]).click()", TRIGGER) # the quick tap's click, < 600 ms
    assert_selector PANEL, visible: :visible, wait: 0.3
    assert_selector "[data-user-menu][data-open]"

    press(x, y)
    assert_no_selector PANEL, visible: :visible, wait: 0.3
  end

  test "on a screen that cannot hover, :hover never shows the menu" do
    touch_screen!
    assert page.evaluate_script("matchMedia('(hover: none)').matches"), "the touch screen cannot hover"
    force_hover("[data-user-menu]")
    assert_no_selector PANEL, visible: :visible, wait: 0.3
  end

  # CI's Chrome and a touch laptop in tablet mode with a mouse plugged in say they cannot hover: the mouse passing over
  # the picture still opens the menu there, and leaving it still closes it (as the top bar's Euro entry does).
  test "where the browser says it cannot hover, the mouse over the picture still opens the menu" do
    touch_screen!
    find(TRIGGER).hover
    assert_selector PANEL, visible: :visible
    find("main", match: :first).hover
    assert_no_selector PANEL, visible: :visible
  end

  test "real light taps on a touch screen: first tap opens, second closes, third opens, one beside it closes" do
    touch_screen!
    x, y = find(TRIGGER).evaluate_script(CENTRE)
    light_tap(x, y)
    assert_selector PANEL, visible: :visible, wait: 0.5
    light_tap(x, y)
    assert_no_selector PANEL, visible: :visible, wait: 0.5
    light_tap(x - 16, y + 8) # a thumb a little off the picture, inside its 48 px area
    assert_selector PANEL, visible: :visible, wait: 0.5
    light_tap(20, 400)
    assert_no_selector PANEL, visible: :visible, wait: 0.5
  end

  test "a tap on a new page opens the menu at the first try, every time" do
    touch_screen!
    3.times do
      x, y = find(TRIGGER).evaluate_script(CENTRE)
      light_tap(x, y)
      assert_selector PANEL, visible: :visible, wait: 0.5
      find(PANEL).click_link(I18n.t("topbar.my_events"))
      assert_current_path my_events_path
      visit events_path
    end
  end

  private

  # A touch pointerdown at a point, sent to what is there (the press an iPhone sends at touch-down).
  def press(left, top)
    page.execute_script(<<~JS, left, top)
      const [x, y] = arguments;
      document.elementFromPoint(x, y).dispatchEvent(new PointerEvent("pointerdown",
        { bubbles: true, cancelable: true, composed: true, pointerType: "touch", clientX: x, clientY: y }));
    JS
  end

  # The element under a finger as Safari leaves it: :hover, though no mouse ever came.
  def force_hover(selector)
    @forced = true
    cdp = page.driver.browser
    cdp.execute_cdp("DOM.enable")
    cdp.execute_cdp("CSS.enable")
    root = cdp.execute_cdp("DOM.getDocument")["root"]["nodeId"]
    node = cdp.execute_cdp("DOM.querySelector", nodeId: root, selector: selector)["nodeId"]
    cdp.execute_cdp("CSS.forcePseudoState", nodeId: node, forcedPseudoClasses: ["hover"])
  end

  # The browser as a phone's: a touch screen with no hover, then the page again so its media queries follow.
  def touch_screen!
    @touch_screen = true
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    visit current_url
  end

  # A finger down and up at once: the browser makes the press, then the click, as a phone does.
  def light_tap(left, top)
    point = [{ x: left, y: top, radiusX: 2, radiusY: 2, force: 0.1 }]
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: "touchStart", touchPoints: point)
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])
  end
end
