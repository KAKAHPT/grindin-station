# frozen_string_literal: true

require "test_helper"

# The bell's pop-up: the unread notifications, dismissed one by one or all at once with turbo streams.
class NotificationsPopoverControllerTest < ActionDispatch::IntegrationTest
  test "the bell's pop-up lists only the unread notifications, each with a dismiss button" do
    user = users(:player_one)
    read = Notification.create!(user: user, kind: "result_contested", read_at: 1.hour.ago)
    unread = Notification.create!(user: user, kind: "result_contested")
    sign_in(user)

    get popover_notifications_path

    assert_response :success
    assert_select "turbo-frame#notifications_popover"
    assert_select "[data-popover-notification]", count: 1
    assert_select "##{ActionView::RecordIdentifier.dom_id(unread, :popover)} form[action=?]",
                  dismiss_notification_path(unread)
    assert_select "##{ActionView::RecordIdentifier.dom_id(read, :popover)}", count: 0
    assert_select "a[href=?]", notifications_path, text: "See all"
  end

  test "each card says how long ago, as the page does, and the rest are counted after the eighth" do
    user = users(:player_one)
    10.times { |i| Notification.create!(user: user, kind: "result_contested", created_at: (i + 4).minutes.ago) }
    sign_in(user)

    get popover_notifications_path

    assert_select "[data-popover-notification]", count: 8
    assert_select "[data-popover-notification]:first-child time", text: "4 min"
    assert_select "[data-notifications-more]", text: "2 more unread"
    assert_select "[data-notifications-dismiss-all]", text: "Clear"
  end

  test "with nothing new there is one card saying so and See all, in the three languages" do
    sign_in(users(:player_one))

    { en: ["No new notifications.", "See all"], pt: ["Sem notificações novas.", "Ver todas"],
      es: ["No hay notificaciones nuevas.", "Ver todas"] }.each do |locale, (none, all)|
      get popover_notifications_path(locale: locale)

      assert_select "[data-notifications-none]", text: none
      assert_select "a[href=?]", notifications_path(locale: locale), text: all
      assert_select "form", count: 0
    end
  end

  test "dismissing marks one notification read and refreshes the pop-up and the bell's count" do
    user = users(:player_one)
    first, second = Array.new(2) { Notification.create!(user: user, kind: "result_contested") }
    other = Notification.create!(user: users(:organizer_user), kind: "judge_call")
    sign_in(user)

    patch dismiss_notification_path(first), params: { popover: 1 }, as: :turbo_stream

    assert_response :success
    assert first.reload.read_at
    assert_nil second.reload.read_at
    assert_select "turbo-stream[action=update][target=notifications_popover]"
    assert_select "turbo-stream[action=replace][target=notifications_unread_count]", text: /1/

    patch dismiss_notification_path(other), params: { popover: 1 }, as: :turbo_stream
    assert_nil other.reload.read_at, "someone else's notification is left alone"
  end

  test "dismiss all from the pop-up answers with turbo streams" do
    user = users(:player_one)
    2.times { Notification.create!(user: user, kind: "result_contested") }
    sign_in(user)

    post mark_all_read_notifications_path, params: { popover: 1 }, as: :turbo_stream

    assert_equal 0, user.unread_notifications_count
    assert_select "turbo-stream[target=notifications_popover] template", text: /No new notifications/
  end

  test "the page's Mark all as read still goes back to the page, even when Turbo asks for streams" do
    user = users(:player_one)
    Notification.create!(user: user, kind: "result_contested")
    sign_in(user)

    post mark_all_read_notifications_path, as: :turbo_stream

    assert_redirected_to notifications_path
    assert_equal 0, user.unread_notifications_count
  end

  private

  def sign_in(user)
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
