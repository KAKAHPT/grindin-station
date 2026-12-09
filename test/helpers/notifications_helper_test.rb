# frozen_string_literal: true

require "test_helper"

# Each notification carries a coloured symbol for its group (owner, 2026-12-05).
class NotificationsHelperTest < ActionView::TestCase
  test "every notification kind has a group symbol" do
    kinds = I18n.t("notifications.kinds", locale: :en).keys.map(&:to_s)
    assert_operator kinds.size, :>=, 20
    kinds.each do |kind|
      assert NotificationsHelper::NOTIFICATION_GROUPS.key?(kind), "#{kind} has a group"
    end
  end

  test "a removed judge's staff notice still reads whole after the staff row is gone" do
    notice = Notification.create!(user: users(:organizer_user), kind: "judge_staff_revoked", subject: nil)

    assert_equal I18n.t("notifications.judge_staff_revoked_gone"), notification_line(notice)
  end

  test "the symbol names its group" do
    html = notification_icon(Notification.new(kind: "round_published"))
    assert_includes html, 'data-notification-icon="round"'
    assert_includes html, "notif-ic-round"
    assert_includes notification_icon(Notification.new(kind: "mentioned")), 'data-notification-icon="mention"'
    assert_includes notification_icon(Notification.new(kind: "something_new")), 'data-notification-icon="other"'
  end
end
