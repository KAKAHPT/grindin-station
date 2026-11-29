# frozen_string_literal: true

require "application_system_test_case"

# The bell opens a pop-up of the unread notifications instead of a page; each one can be dismissed there, and the
# bell's count follows. "See all" still opens the notifications page.
class NotificationsPopoverTest < ApplicationSystemTestCase
  test "the bell opens the pop-up, a notification is dismissed there and the count drops" do
    user = users(:player_one)
    user.update!(password: "password123")
    2.times { Notification.create!(user: user, kind: "result_contested") }
    sign_in_as(user)
    visit events_path

    find("[data-notifications-bell]").click
    assert_current_path events_path, ignore_query: true
    assert_selector "[data-popover-notification]", count: 2
    assert_selector "[data-notifications-bell] [data-unread-count]", text: "2"

    first("[data-notification-dismiss]").click
    assert_selector "[data-popover-notification]", count: 1
    assert_selector "[data-notifications-bell] [data-unread-count]", text: "1"

    # The bell opens again after a dismiss (the frame keeps its source) and shows the one left.
    find("body").send_keys(:escape)
    assert_no_selector "#notifications-popover", visible: :visible
    find("[data-notifications-bell]").click
    assert_selector "[data-popover-notification]", count: 1

    find("[data-notifications-dismiss-all]").click
    assert_selector "[data-notifications-none]"
    assert_no_selector "[data-notifications-bell] [data-unread-count]"
    assert_equal 0, user.unread_notifications_count

    find("body").send_keys(:escape)
    assert_no_selector "#notifications-popover", visible: :visible
    assert_equal "false", find("[data-notifications-bell]")["aria-expanded"]
  end
end
