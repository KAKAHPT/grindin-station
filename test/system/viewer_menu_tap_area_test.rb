# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-15, later: the first tap on the viewer's picture still often did something else, and the
# picture turned square for a moment. The picture is 28 px: a thumb a few pixels off fell on the bar, and an iPhone
# gives a tap's click to the nearest thing that takes clicks, the bell beside it, since the picture took none. A finger
# on it pressed the <img> itself, which an iPhone lifts as a square (its press-and-hold preview). Its tap area is now
# 48 px, it takes the click itself, and the finger presses its button, never the picture.
class ViewerMenuTapAreaTest < ApplicationSystemTestCase
  PANEL = "[data-user-menu-panel]"
  TRIGGER = "[data-user-menu] .topbar-me-trigger"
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

  test "a touch a little beside the picture opens it, and the bell keeps its own place" do
    [[390, 844], [360, 780]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit events_path
      x, y = find(TRIGGER).evaluate_script(CENTRE)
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
    trigger = find(TRIGGER)
    touch_point(150, 28)
    trigger.execute_script(CLICK)
    assert_selector PANEL, visible: :visible, wait: 0.3

    touch_point(150, 28)
    assert_no_selector PANEL, visible: :visible, wait: 0.3
    trigger.execute_script(CLICK)
    assert_no_selector PANEL, visible: :visible, wait: 0.3
  end

  test "a finger on the picture presses its button, not the image" do
    users(:organizer_user).avatar.attach(io: file_fixture("cover1.jpg").open, filename: "me.jpg",
                                         content_type: "image/jpeg")
    visit events_path
    trigger = find(TRIGGER)
    assert trigger.has_css?("img", visible: :all)
    x, y = trigger.evaluate_script(CENTRE)
    assert_equal "topbar-me-trigger", page.evaluate_script("document.elementFromPoint(#{x}, #{y}).className")
  end

  private

  # A touch on a spot: the pointerdown an iPhone sends, with no focus change and no click.
  def touch_point(left, top)
    page.execute_script(<<~JS, left, top)
      const [x, y] = arguments;
      document.elementFromPoint(x, y).dispatchEvent(new PointerEvent("pointerdown", {
        bubbles: true, cancelable: true, composed: true, pointerType: "touch", clientX: x, clientY: y }));
    JS
  end
end
