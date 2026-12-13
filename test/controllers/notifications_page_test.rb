# frozen_string_literal: true

require "test_helper"

# The notifications page, owner's option B (2026-12-13): one glass box with the title and Mark all as read, an
# All · Unread switch, and an X on each unread notice that marks it read where it is, without leaving the page.
class NotificationsPageTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:player_one)
    @user.update!(password: "password123")
    @old = Notification.create!(user: @user, kind: "result_contested", created_at: 2.days.ago,
                                read_at: 1.day.ago)
    @new = Notification.create!(user: @user, kind: "result_contested", created_at: 5.minutes.ago)
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end

  test "one box with the title, the switch with the unread count and Mark all as read" do
    get notifications_path

    assert_select "section[data-notifications-page] h1", text: "Notifications"
    assert_select "[data-notifications-filter] a[aria-current=page]", text: "All"
    assert_select "[data-notifications-filter] a[href=?]", notifications_path(filter: "unread"), text: "Unread · 1"
    assert_select "[data-notifications-page] form[action=?]", mark_all_read_notifications_path
    assert_select "[data-notification]", count: 2
  end

  test "each notice says how long ago, short" do
    get notifications_path

    assert_select "[data-notification][data-unread] time[data-ago]", text: "5 min"
    assert_select "[data-notification]:not([data-unread]) time[data-ago]", text: "2 d"
  end

  test "only unread notices have an X" do
    get notifications_path

    assert_select "[data-notification][data-unread] form[action=?]", dismiss_notification_path(@new)
    assert_select "[data-notification]:not([data-unread]) form", count: 0
  end

  test "Unread lists only the unread notices" do
    get notifications_path(filter: "unread")

    assert_select "[data-notifications-filter] a[aria-current=page]", text: "Unread · 1"
    assert_select "[data-notification]", count: 1
    assert_select "[data-notification][data-unread]", count: 1
  end

  test "nothing unread says so on Unread" do
    @new.update!(read_at: Time.current)

    get notifications_path(filter: "unread")

    assert_select "[data-notification]", count: 0
    assert_select "[data-notifications-page] p", text: "No new notifications."
    assert_select "[data-notifications-filter] a", text: "Unread"
  end

  test "the X marks it read and redraws the box in place, keeping the switch" do
    patch dismiss_notification_path(@new), params: { page: 1, filter: "unread" }, as: :turbo_stream

    assert_not_nil @new.reload.read_at
    assert_select "turbo-stream[action=replace][target=notifications_page] template" do
      assert_select "[data-notification]", count: 0
      assert_select "[data-notifications-filter] a[aria-current=page]", text: "Unread"
    end
    assert_select "turbo-stream[target=notifications_unread_count]"
  end

  test "Mark all as read goes back to the same switch" do
    post mark_all_read_notifications_path, params: { filter: "unread" }

    assert_redirected_to notifications_path(filter: "unread")
    assert_equal 0, @user.unread_notifications_count
  end

  test "an unknown filter shows everything" do
    get notifications_path(filter: "nope")

    assert_select "[data-notification]", count: 2
  end
end
