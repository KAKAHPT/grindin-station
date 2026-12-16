# frozen_string_literal: true

require "test_helper"

module Admin
  # A site admin takes a tournament off the Road to Euro and puts it back (owner, 2026-12-16).
  class RoadEventsControllerTest < ActionDispatch::IntegrationTest
    setup do
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                       state: :registration_open)
      @event.update_columns(road_ticket_count: 2) # rubocop:disable Rails/SkipsModelValidations
    end

    teardown { Features.settings = nil }

    test "an admin takes a qualifier off and puts it back, audited, back to the page" do
      sign_in users(:admin_user)

      assert_difference -> { AuditEvent.where(action: "road_event_excluded").count }, 1 do
        patch admin_road_event_path(@event, to: "out")
      end
      assert_redirected_to road_path
      assert @event.reload.road_excluded

      assert_difference -> { AuditEvent.where(action: "road_event_included").count }, 1 do
        patch admin_road_event_path(@event, to: "in")
      end
      assert_not @event.reload.road_excluded
    end

    test "back to the list it came from; nothing is audited when nothing changes" do
      sign_in users(:admin_user)
      patch admin_road_event_path(@event, to: "out", show: "played", country: "PT")
      assert_redirected_to road_path(show: "played", country: "PT")

      assert_no_difference("AuditEvent.count") { patch admin_road_event_path(@event, to: "out") }
      assert @event.reload.road_excluded
    end

    test "anything but out or in changes nothing; a tournament that gives no ticket is 404" do
      sign_in users(:admin_user)
      patch admin_road_event_path(@event, to: "maybe")
      assert_response :not_found
      assert_not @event.reload.road_excluded

      @event.update_columns(road_ticket_count: nil) # rubocop:disable Rails/SkipsModelValidations
      patch admin_road_event_path(@event, to: "out")
      assert_response :not_found
    end

    test "an organizer, a visitor, and anyone while the module is off get 404" do
      patch admin_road_event_path(@event, to: "out")
      assert_response :not_found

      sign_in users(:organizer_user)
      patch admin_road_event_path(@event, to: "out")
      assert_response :not_found
      assert_not @event.reload.road_excluded

      delete session_path
      sign_in users(:admin_user)
      Features.settings = Features.launch
      patch "/admin/road/events/#{@event.id}?to=out"
      assert_response :not_found
    end

    private

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
