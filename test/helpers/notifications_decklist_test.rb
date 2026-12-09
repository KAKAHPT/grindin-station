# frozen_string_literal: true

require "test_helper"

# The deploy-day notice of Moxfield decks (Decklists::Rollout) asks link-only registrations to confirm their deck.
class NotificationsDecklistTest < ActionView::TestCase
  tests NotificationsHelper
  test "rollout adds the confirm sentence to link-only registrations" do
    SiteSetting.where(key: Decklists::Rollout::DONE_KEY).delete_all
    event = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    Decklists::Rollout.call
    linked, plain = event.event_participants.order(:created_at).to_a
    linked.update_columns(decklist: "https://moxfield.com/decks/abc") # rubocop:disable Rails/SkipsModelValidations
    line = ->(entry) { strip_tags(notification_line(Notification.find_by!(kind: "decklist_public", subject: entry))) }

    assert_includes line.call(linked), I18n.t("notifications.decklist_confirm")
    assert_includes line.call(linked), event.name
    assert_not_includes line.call(plain), I18n.t("notifications.decklist_confirm")
    assert_includes notification_line(Notification.find_by!(subject: plain)), account_path(anchor: "decklists")
  end
end
