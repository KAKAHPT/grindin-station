# frozen_string_literal: true

require "test_helper"

# Finishing a Road to Euro qualifier starts its 7 days and tells its organizers (owner, 2026-12-16).
class FinishRoadNoticeTest < ActiveJob::TestCase
  test "the finish job starts the deadline of a qualifier" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    event.update!(road_ticket_count: 1)

    Tournaments::FinishTournamentJob.perform_now(event)

    assert event.reload.road_due_at
    assert Notification.exists?(kind: "road_tickets_due", subject: event, user: users(:organizer_user))
  end

  test "a tournament that gives no tickets gets nothing" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)

    Tournaments::FinishTournamentJob.perform_now(event)

    assert_nil event.reload.road_due_at
    assert_not Notification.exists?(kind: "road_tickets_due")
  end
end
