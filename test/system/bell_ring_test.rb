# frozen_string_literal: true

require "application_system_test_case"

# The bell is a round dark button with a thin light edge; with unread notifications it glows with a soft red ring and
# the count sits on its corner (owner's option C of four, 2026-12-06).
class BellRingTest < ApplicationSystemTestCase
  setup do
    @user = users(:player_one)
    @user.update!(password: "password123")
  end

  test "with unread notifications the round bell glows red and the count sits on its corner" do
    Notification.create!(user: @user, kind: "result_contested")
    sign_in_as(@user)
    use_phone_viewport(width: 390, height: 844)
    visit events_path

    bell = look("[data-notifications-bell]")
    assert_equal [38, 38], bell["size"]
    assert_equal "rgb(38, 43, 49)", bell["background"]
    assert_equal "rgba(255, 255, 255, 0.2)", bell["edge"]
    assert_includes bell["shadow"], "rgba(220, 38, 38"
    assert_equal "absolute", look("[data-notifications-bell] [data-unread-count]")["position"]
  end

  test "with nothing unread the round bell has no red glow" do
    sign_in_as(@user)
    use_phone_viewport(width: 390, height: 844)
    visit events_path

    bell = look("[data-notifications-bell]")
    assert_equal [38, 38], bell["size"]
    assert_equal "rgb(38, 43, 49)", bell["background"]
    assert_not_includes bell["shadow"], "rgba(220, 38, 38"
  end

  private

  def look(selector)
    find(selector)
    page.evaluate_script(<<~JS)
      (() => {
        const el = document.querySelector(#{selector.to_json});
        const s = getComputedStyle(el);
        const r = el.getBoundingClientRect();
        return { size: [Math.round(r.width), Math.round(r.height)], background: s.backgroundColor,
                 edge: s.borderTopColor, shadow: s.boxShadow, position: s.position };
      })()
    JS
  end
end
