# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-15 (iPhone): with the viewer's menu open, a tap somewhere that is not the menu should close
# it at once; it lagged, and sometimes took a second tap. The menu opened only on CSS :hover and :focus-within, and on
# an iPhone both stay after a tap on a part of the page that is not a button (the space between the two cards and
# beside Log out counted as the menu too). A touch outside the cards now closes it, a second tap on the picture too;
# a mouse still opens it by passing over the picture.
class ViewerMenuTapTest < ApplicationSystemTestCase
  PANEL = "[data-user-menu-panel]"
  CENTRE = "(r => [r.left + r.width / 2, r.top + r.height / 2])(this.getBoundingClientRect())"
  BESIDE = [[0, -19], [0, 19], [-19, 0], [19, 0]].freeze # inside the 48 px tap area, outside the 28 px picture
  CLICK = "this.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }))"
  ON_BELL = <<~JS
    (b => !!document.elementFromPoint(b.left + 2, b.top + b.height / 2).closest("[data-notifications-bell]"))(
      document.querySelector("[data-notifications-bell]").getBoundingClientRect())
  JS

  setup do
    use_phone_viewport
    sign_in_as users(:organizer_user)
    visit events_path
  end

  test "a touch on the page outside the menu closes it at once" do
    tap_picture
    assert_selector PANEL, visible: :visible
    touch_point(20, 300)
    assert_no_selector PANEL, visible: :visible, wait: 0.3
  end

  test "a touch in the space between the cards or beside Log out closes it too" do
    tap_picture
    gap = page.evaluate_script(<<~JS)
      (() => { const [a, b] = document.querySelectorAll(".topbar-me-group");
               return { x: a.getBoundingClientRect().left + 20,
                        y: (a.getBoundingClientRect().bottom + b.getBoundingClientRect().top) / 2 }; })()
    JS
    touch_point(gap["x"], gap["y"])
    assert_no_selector PANEL, visible: :visible, wait: 0.3

    tap_picture
    out = page.evaluate_script("document.querySelector('.topbar-me-out').getBoundingClientRect().toJSON()")
    touch_point(out["left"] - 30, out["top"] + (out["height"] / 2))
    assert_no_selector PANEL, visible: :visible, wait: 0.3
  end

  test "a second tap on the picture closes it, a third opens it again" do
    tap_picture
    assert_selector PANEL, visible: :visible
    tap_picture
    assert_no_selector PANEL, visible: :visible, wait: 0.3
    tap_picture
    assert_selector PANEL, visible: :visible
  end

  test "a touch on a line of the menu does not close it before the link opens" do
    tap_picture
    line = find("#{PANEL} a", text: I18n.t("topbar.my_events"))
    touch_point(*line.evaluate_script("(r => [r.left + 10, r.top + 10])(this.getBoundingClientRect())"))
    assert_selector PANEL, visible: :visible
    line.click
    assert_current_path my_events_path
  end

  # Owner on staging, 2026-12-15, after the fix above: the first tap on the picture often did nothing and a second was
  # needed. The menu still waited for Safari's :hover or focus after the tap, which an iPhone does not always give; the
  # tap alone now opens it, and a second tap alone closes it.
  test "a bare touch on the picture opens it at once, with no hover or focus from the browser" do
    centre = find("[data-user-menu] .topbar-me-trigger").evaluate_script(CENTRE)
    touch_point(*centre)
    assert_selector PANEL, visible: :visible, wait: 0.3
    touch_point(*centre)
    assert_no_selector PANEL, visible: :visible, wait: 0.3
    touch_point(*centre)
    assert_selector PANEL, visible: :visible, wait: 0.3
    touch_point(20, 300)
    assert_no_selector PANEL, visible: :visible, wait: 0.3
  end

  # Owner on staging, 2026-12-15, later: the first tap on the picture still often did something else. The picture is
  # 28 px: a thumb a few pixels off fell on the bar, and an iPhone gives a tap's click to the nearest thing that takes
  # clicks, the bell beside it, since the picture took none. Its tap area is now 48 px and it takes the click itself.
  test "a touch a little beside the picture opens it, and the bell keeps its own place" do
    [[390, 844], [360, 780]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit events_path
      x, y = find("[data-user-menu] .topbar-me-trigger").evaluate_script(CENTRE)
      BESIDE.each do |dx, dy|
        touch_point(x + dx, y + dy)
        assert_selector PANEL, visible: :visible, wait: 0.3
        touch_point(20, 300)
        assert_no_selector PANEL, visible: :visible, wait: 0.3
      end
      assert page.evaluate_script(ON_BELL), "the picture's tap area covers the bell at #{width} px"
    end
  end

  test "a click the iPhone moves onto the picture opens it; one after a press that closed it does not" do
    trigger = find("[data-user-menu] .topbar-me-trigger")
    touch_point(150, 28)
    trigger.execute_script(CLICK)
    assert_selector PANEL, visible: :visible, wait: 0.3

    touch_point(150, 28)
    assert_no_selector PANEL, visible: :visible, wait: 0.3
    trigger.execute_script(CLICK)
    assert_no_selector PANEL, visible: :visible, wait: 0.3
  end

  private

  # A tap as an iPhone gives it: a touch pointerdown, then focus and a click on the picture (which leaves :hover on it).
  def tap_picture
    trigger = find("[data-user-menu] .topbar-me-trigger")
    touch_point(*trigger.evaluate_script(CENTRE))
    trigger.click
  end

  # A touch on a spot that is not a button: the pointerdown an iPhone sends, with no focus change and no click.
  def touch_point(left, top)
    page.execute_script(<<~JS, left, top)
      const [x, y] = arguments;
      const target = document.elementFromPoint(x, y);
      target.dispatchEvent(new PointerEvent("pointerdown", { bubbles: true, cancelable: true, composed: true,
                                                             pointerType: "touch", clientX: x, clientY: y }));
    JS
  end
end
