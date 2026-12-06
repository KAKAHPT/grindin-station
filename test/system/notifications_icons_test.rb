# frozen_string_literal: true

require "application_system_test_case"

# The bell's pop-up (owner, 2026-12-05): a lighter grey, and a coloured symbol before each notice by its kind; the
# notifications page shows the same symbols.
class NotificationsIconsTest < ApplicationSystemTestCase
  include SeenColour

  test "each notice has its group's symbol and the pop-up is lighter" do
    user = users(:player_one)
    %w[round_published mentioned result_contested].each { |kind| Notification.create!(user: user, kind: kind) }
    sign_in_as(user)
    visit events_path

    find("[data-notifications-bell]").click
    assert_selector "[data-popover-notification]", count: 3
    %w[round mention judge].each do |group|
      assert_selector "[data-popover-notification] [data-notification-icon='#{group}'] svg"
    end
    assert_operator seen(".notif-pop"), :>=, 210, "the pop-up is a lighter grey"

    visit notifications_path
    assert_selector "[data-notification] [data-notification-icon='round'] svg"
  end
end
