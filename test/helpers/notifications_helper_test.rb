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

  test "a Road notice reads the event, the tickets and the day, opens the holders card and shows the logo" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    event.update!(road_ticket_count: 2)
    event.update_columns(road_due_at: Time.zone.local(2026, 12, 23, 18, 0)) # rubocop:disable Rails/SkipsModelValidations
    notice = Notification.create!(user: users(:organizer_user), kind: "road_tickets_due", subject: event)

    line = notification_line(notice)
    assert_includes line, I18n.t("notifications.kinds.road_tickets_due", event: event.name, count: 2, due: "23 Dec")
    assert_includes line, edit_organizer_tournament_path(event, anchor: "road-tickets")
    icon = notification_icon(notice)
    assert_includes icon, "notif-ic-road"
    assert_includes icon, "cedh-euro-logo"
  end

  test "Grindin's pick names the holders and who was passed over" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    event.update!(road_ticket_count: 1)
    first, second = event.event_participants.order(:created_at).to_a
    event.road_tickets.create!(event_participant: second, number: 1)
    event.update_columns(road_passed_over_ids: [first.id]) # rubocop:disable Rails/SkipsModelValidations
    notice = Notification.create!(user: users(:organizer_user), kind: "road_tickets_auto_given", subject: event)

    line = notification_line(notice)
    assert_includes line, "#{second.player.name} (#{my_ordinal(second.final_position)})" if second.final_position
    assert_includes line, second.player.name
    assert_includes line, I18n.t("notifications.road_passed", names: first.player.name, count: 1)
  end

  test "the symbol names its group" do
    html = notification_icon(Notification.new(kind: "round_published"))
    assert_includes html, 'data-notification-icon="round"'
    assert_includes html, "notif-ic-round"
    assert_includes notification_icon(Notification.new(kind: "mentioned")), 'data-notification-icon="mention"'
    assert_includes notification_icon(Notification.new(kind: "something_new")), 'data-notification-icon="other"'
  end
end
