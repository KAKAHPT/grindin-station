# frozen_string_literal: true

require "application_system_test_case"

# The bell's pop-up: a coloured symbol before each notice by its kind (owner, 2026-12-05), the notifications page
# shows the same symbols; the pop-up is smoked glass (owner's option A3, 2026-12-08).
class NotificationsIconsTest < ApplicationSystemTestCase
  test "each notice has its group's symbol and the pop-up is smoked glass" do
    user = users(:player_one)
    %w[round_published mentioned result_contested].each { |kind| Notification.create!(user: user, kind: kind) }
    sign_in_as(user)
    visit events_path

    find("[data-notifications-bell]").click
    assert_selector "[data-popover-notification]", count: 3
    %w[round mention judge].each do |group|
      assert_selector "[data-popover-notification] [data-notification-icon='#{group}'] svg"
    end
    pop = page.evaluate_script(<<~JS)
      (() => {
        const s = getComputedStyle(document.querySelector(".notif-pop"));
        return { bg: s.backgroundColor, blur: s.backdropFilter };
      })()
    JS
    assert_equal "rgba(28, 31, 35, 0.86)", pop["bg"]
    assert_equal "blur(14px)", pop["blur"]

    visit notifications_path
    assert_selector "[data-notification] [data-notification-icon='round'] svg"
    # The symbol alone in its colour, no tile (owner, 2026-12-24).
    icon = page.evaluate_script(<<~JS)
      (() => { const s = getComputedStyle(document.querySelector("[data-notification] .notif-ic"));
               return [s.backgroundColor, s.borderTopWidth, s.width]; })()
    JS
    assert_equal ["rgba(0, 0, 0, 0)", "0px", "24px"], icon
  end
end
