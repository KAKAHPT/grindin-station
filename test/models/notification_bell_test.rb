# frozen_string_literal: true

require "test_helper"
require "turbo/broadcastable/test_helper"

# The bell's count follows new notices on every page, live (owner, 2026-12-12: people only notice the notice).
class NotificationBellTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include Turbo::Broadcastable::TestHelper

  setup { @user = users(:organizer_user) }

  test "a new notice sends the person's bell its new count" do
    @user.notifications.update_all(read_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    Notification.create!(user: @user, kind: "judge_call")
    perform_enqueued_jobs

    streams = capture_turbo_stream_broadcasts([@user, :notifications])
    assert_equal 1, streams.size
    assert_equal "notifications_unread_count", streams.first["target"]
    assert_includes streams.first.to_html, ">1</span>"
  end

  test "notices written together (insert_all) send each person's bell once" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    judge = User.create!(name: "Judge", email_address: "j-#{SecureRandom.hex(3)}@example.com", password: "password123")
    EventStaff.create!(event: tournament, user: judge, role: "judge")
    StaffMessages::Send.call(event: tournament, sender: @user, body: "Table 2, please")
    perform_enqueued_jobs

    assert_equal 1, capture_turbo_stream_broadcasts([judge, :notifications]).size
    assert_empty capture_turbo_stream_broadcasts([@user, :notifications]), "the sender gets nothing"
  end

  test "a message to the players sends each player's bell" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    player = tournament.event_participants.joins(:player).first.player.user
    EventMessages::Send.call(event: tournament, sender: @user, body: "Lunch at one")
    perform_enqueued_jobs

    assert_equal 1, capture_turbo_stream_broadcasts([player, :notifications]).size
  end
end
