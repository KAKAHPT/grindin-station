# frozen_string_literal: true

require "application_system_test_case"

# iOS Safari's swipe from the side of the screen (back / forward) is off (owner, 2026-12-06): under a Turbo page Safari
# had no picture of the previous page and showed a blank white one. A touch starting at the very edge has its default
# cancelled, which keeps Safari from starting the gesture; touches elsewhere, and pinches, are left alone. Only there:
# on Android a thumb that starts near the side scrolls the page like any other (2026-12-23).
class EdgeSwipeTest < ApplicationSystemTestCase
  test "a touch at either edge is cancelled, one inside the page is not" do
    use_phone_viewport(width: 390, height: 844)
    visit events_path
    as_iphone

    assert touch_cancelled?(5)
    assert touch_cancelled?(385)
    assert_not touch_cancelled?(195)
    assert_not touch_cancelled?(5, fingers: 2)
  end

  test "on Android a touch at the edge is left alone" do
    use_phone_viewport(width: 390, height: 844)
    visit events_path

    assert_not touch_cancelled?(5)
    assert_not touch_cancelled?(385)
  end

  # The organizer menu's tab sits on the left edge, 24 px wide: its taps were cancelled with the swipe, so the menu
  # opened late or not at all on an iPhone (owner, 2026-12-06). A touch that starts on a control is a tap, not a swipe.
  test "a touch on a control at the edge, as the organizer menu's tab, is not cancelled" do
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(users(:organizer_user))
    visit organizer_root_path
    as_iphone

    assert_selector "[data-organizer-menu-tab]"
    assert_not touch_cancelled?(10, on: "[data-organizer-menu-tab]")
    assert touch_cancelled?(5)

    find("[data-organizer-menu-tab]").click
    assert_selector "[data-organizer-sidebar] [data-sidebar-line=dashboard]"
  end

  # Opened from the Home Screen (phone notices ask for it) there is no Back button: the swipe is the way back.
  test "from the Home Screen the swipe stays" do
    use_phone_viewport(width: 390, height: 844)
    visit events_path
    as_iphone
    page.execute_script("Object.defineProperty(navigator, 'standalone', { value: true })")
    assert_not touch_cancelled?(5)
  end

  private

  def touch_cancelled?(left, fingers: 1, on: nil)
    page.evaluate_script(<<~JS)
      (() => {
        const target = #{on ? "document.querySelector(#{on.to_json})" : 'document.body'};
        const touches = Array.from({ length: #{fingers} }, (_, i) =>
          new Touch({ identifier: i, target, clientX: #{left} + i * 40, clientY: 400 }));
        const event = new TouchEvent("touchstart", { touches, targetTouches: touches, changedTouches: touches,
                                                    bubbles: true, cancelable: true });
        target.dispatchEvent(event); return event.defaultPrevented;
      })()
    JS
  end
end
