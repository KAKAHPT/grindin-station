# frozen_string_literal: true

require "test_helper"

# The deploy-day notice of Moxfield decks (decklist_public) asks link-only registrations to confirm their deck.
class NotificationsDecklistTest < ActionView::TestCase
  tests NotificationsHelper
  test "the decklist notice adds the confirm sentence to link-only registrations" do
    event = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    linked, plain = event.event_participants.order(:created_at).to_a
    [linked, plain].each do |entry|
      Notification.create!(user: entry.player.user, kind: "decklist_public", subject: entry)
    end
    linked.update_columns(decklist: "https://moxfield.com/decks/abc") # rubocop:disable Rails/SkipsModelValidations
    line = ->(entry) { strip_tags(notification_line(Notification.find_by!(kind: "decklist_public", subject: entry))) }

    assert_includes line.call(linked), I18n.t("notifications.decklist_confirm")
    assert_includes line.call(linked), event.name
    assert_not_includes line.call(plain), I18n.t("notifications.decklist_confirm")
    assert_includes notification_line(Notification.find_by!(subject: plain)), account_path(section: "visibility")
  end
end
