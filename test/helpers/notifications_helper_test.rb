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

  test "a Staff notice names the event and the role and opens the event's organizer page" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    on_tournament = EventStaff.create!(event: tournament, user: users(:player_one), role: "organizer")
    on_league = EventStaff.create!(event: league, user: users(:player_one), role: "judge")

    line = notification_line(Notification.create!(user: users(:player_one), kind: "staff_added",
                                                  subject: on_tournament))
    assert_includes line, I18n.t("notifications.kinds.staff_added", event: tournament.name, role: "Organizer")
    assert_includes line, organizer_tournament_path(tournament)
    league_line = notification_line(Notification.create!(user: users(:player_one), kind: "staff_added",
                                                         subject: on_league))
    assert_includes league_line, organizer_league_path(league)
    assert_equal "staff", NotificationsHelper::NOTIFICATION_GROUPS.fetch("staff_added")
  end

  test "a Staff notice reads whole once the person has left the Staff" do
    notice = Notification.create!(user: users(:player_one), kind: "staff_added", subject: nil)

    assert_equal I18n.t("notifications.staff_added_gone"), notification_line(notice)
  end

  test "Stream Kit notices: who asks, and the last day only when there is one" do
    organizer = event_organizers(:standard_organizer)
    asked = notification_line(Notification.create!(user: users(:admin_user), kind: "stream_kit_asked",
                                                   subject: organizer))
    assert_includes asked, "#{organizer.name} asks for the Stream Kit"
    assert_includes asked, admin_stream_kits_path
    gone = Notification.create!(user: users(:admin_user), kind: "stream_kit_asked", subject: nil)
    assert_equal I18n.t("notifications.stream_kit_asked_gone"), notification_line(gone)

    kit = StreamKit::Kit.create!(event_organizer: organizer)
    given = Notification.create!(user: organizer.user, kind: "stream_kit_given", subject: kit)
    assert_no_match(/until/, notification_line(given))
    kit.update!(ends_on: Date.new(2027, 3, 31))
    I18n.with_locale(:pt) { assert_includes notification_line(given.reload), "até 31 mar 2027" }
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

  # Final review, 2026-12-16: the notice names what Grindin gave, never the organizer's own pick, and reads whole
  # when none of Grindin's picks is left (all passed over, or the organizer changed them).
  test "Grindin's pick names only the tickets Grindin gave, and reads whole when none is left" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    event.update!(road_ticket_count: 2)
    first, second = event.event_participants.order(:created_at).to_a
    event.road_tickets.create!(event_participant: first, number: 1, given_by: users(:organizer_user))
    grindin = event.road_tickets.create!(event_participant: second, number: 2)
    notice = Notification.create!(user: users(:organizer_user), kind: "road_tickets_auto_given", subject: event)

    line = notification_text(notice)
    assert_includes line, second.player.name
    assert_not_includes line, first.player.name

    grindin.destroy!
    line = notification_text(Notification.find(notice.id))
    assert_not_includes line, first.player.name
    assert_no_match(/ to ,| to \.|to\s*$/, line)
    assert_includes line, event.name
  end

  test "the symbol names its group" do
    html = notification_icon(Notification.new(kind: "round_published"))
    assert_includes html, 'data-notification-icon="round"'
    assert_includes html, "notif-ic-round"
    assert_includes notification_icon(Notification.new(kind: "mentioned")), 'data-notification-icon="mention"'
    assert_includes notification_icon(Notification.new(kind: "something_new")), 'data-notification-icon="other"'
  end
end
