# frozen_string_literal: true

require "application_system_test_case"

# iOS Safari's swipe from the side of the screen (back / forward) is off (owner, 2026-12-06): under a Turbo page Safari
# had no picture of the previous page and showed a blank white one. A touch starting at the very edge has its default
# cancelled, which keeps Safari from starting the gesture; touches elsewhere, and pinches, are left alone.
class EdgeSwipeTest < ApplicationSystemTestCase
  test "a touch at either edge is cancelled, one inside the page is not" do
    use_phone_viewport(width: 390, height: 844)
    visit events_path

    assert touch_cancelled?(5)
    assert touch_cancelled?(385)
    assert_not touch_cancelled?(195)
    assert_not touch_cancelled?(5, fingers: 2)
  end

  private

  def touch_cancelled?(left, fingers: 1)
    page.evaluate_script(<<~JS)
      (() => {
        const touches = Array.from({ length: #{fingers} }, (_, i) =>
          new Touch({ identifier: i, target: document.body, clientX: #{left} + i * 40, clientY: 400 }));
        const event = new TouchEvent("touchstart", { touches, targetTouches: touches, changedTouches: touches,
                                                    bubbles: true, cancelable: true });
        document.body.dispatchEvent(event);
        return event.defaultPrevented;
      })()
    JS
  end
end
