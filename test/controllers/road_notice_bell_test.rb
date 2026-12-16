# frozen_string_literal: true

require "test_helper"

# A Road to Euro notice in the bell's pop-up and on the notices page: the logo tile and the link to the holders card.
class RoadNoticeBellTest < ActionDispatch::IntegrationTest
  test "the pop-up and the page draw Road notices" do
    events =
      Array.new(2) do
        event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                        state: :finished)
        event.update!(road_ticket_count: 1)
        event.update_columns(road_due_at: 7.days.from_now) # rubocop:disable Rails/SkipsModelValidations
        %w[road_tickets_due road_tickets_auto_given].each do |kind|
          Notification.create!(user: users(:organizer_user), kind: kind, subject: event)
        end
        event
      end
    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }

    get root_path
    assert_select "[data-notification-icon=road] img[src*='cedh-euro-logo']", minimum: 1
    get notifications_path
    assert_response :success
    events.each do |event|
      assert_select "a[href=?]", edit_organizer_tournament_path(event, anchor: "road-tickets")
    end
  end
end
