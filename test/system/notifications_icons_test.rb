# frozen_string_literal: true

require "application_system_test_case"

# The bell's pop-up: a coloured symbol before each notice by its kind (owner, 2026-12-05), the notifications page
# shows the same symbols, bare since 2026-12-24; each notice is a loose dark card (owner's window B, 2026-12-24).
class NotificationsIconsTest < ApplicationSystemTestCase
  test "each notice has its group's symbol, bare, on a loose dark card in the bell's window" do
    user = users(:player_one)
    %w[round_published mentioned result_contested].each { |kind| Notification.create!(user: user, kind: kind) }
    sign_in_as(user)
    visit events_path

    find("[data-notifications-bell]").click
    assert_selector "[data-popover-notification]", count: 3
    %w[round mention judge].each do |group|
      assert_selector "[data-popover-notification] [data-notification-icon='#{group}'] svg"
    end
    assert_equal ["rgba(0, 0, 0, 0)", "none"], look(".notif-pop"), "no panel behind the cards"
    assert_equal ["rgb(28, 31, 36)", "none"], look(".notif-item"), "nothing of the page shows through"
    assert_equal "rgba(0, 0, 0, 0)", look(".notif-item .notif-ic").first

    visit notifications_path
    assert_selector "[data-notification] [data-notification-icon='round'] svg"
    assert_equal "rgba(0, 0, 0, 0)", look("[data-notification] .notif-ic").first, "no tile on the page either"
  end

  private

  def look(selector)
    page.evaluate_script(<<~JS)
      (s => [s.backgroundColor, s.backdropFilter])(getComputedStyle(document.querySelector(#{selector.to_json})))
    JS
  end
end
