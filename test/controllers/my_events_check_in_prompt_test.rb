# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-13 (option A): on /my-events, each event whose check-in is open and where the player has not checked
# in shows the event page's check-in prompt at the top, with the event's name, and Check in comes back to the list.
class MyEventsCheckInPromptTest < ActionDispatch::IntegrationTest
  OPEN = Time.zone.local(2026, 11, 7, 11, 30)

  setup do
    org = event_organizers(:standard_organizer)
    @user = User.create!(name: "Fresh Player", email_address: "fresh@example.com", password: "password123")
    @first = open_tournament(org, "Nationals Lisboa", 14)
    @second = open_tournament(org, "Porto Open", 13)
    @later = TournamentBuilder.build(players: 4, organizer: org, state: :registration_open)
    @later.update!(start_time: Time.zone.local(2026, 11, 20, 14, 0), end_time: Time.zone.local(2026, 11, 20, 22, 0))
    travel_to(OPEN - 1.day) do
      [@first, @second, @later].each { |event| Registrations::Enroll.call(event: event, player: @user.player) }
    end
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end

  def open_tournament(org, name, hour)
    event = TournamentBuilder.build(players: 4, organizer: org, state: :registration_open)
    event.update!(name: name, start_time: Time.zone.local(2026, 11, 7, hour, 0), check_in_opens_hours_before: 3,
                  end_time: Time.zone.local(2026, 11, 7, 22, 0))
    event
  end

  test "each event with check-in open has its prompt at the top, soonest first, with the event's name" do
    travel_to OPEN do
      get my_events_path
      assert_response :success
      assert_select "[data-check-in-prompt]", 2
      assert_select "[data-check-in-prompt] a.cip-event", text: "Porto Open"
      assert_select "[data-check-in-prompt]:first-of-type a.cip-event[href=?]", play_event_path(@second.slug)
      assert_select "[data-check-in-prompt] form[action=?] input[name=from][value=my_events]",
                    check_in_tournament_event_participants_path(@first)
      # Above the player's own list.
      assert_match(/data-check-in-prompt.*data-my-playing/m, response.body)
    end
  end

  test "Check in from the prompt comes back to My events and that prompt is gone" do
    travel_to OPEN do
      patch check_in_tournament_event_participants_path(@first), params: { from: "my_events" }
      assert_redirected_to my_events_path
      follow_redirect!
      assert_select "[data-check-in-prompt]", 1
      assert_select "[data-check-in-prompt] a.cip-event", text: "Porto Open"
    end
  end

  test "a search or another tab does not hide the prompts" do
    travel_to OPEN do
      get my_events_path(q: "nothing like it")
      assert_select "[data-check-in-prompt]", 2
      get my_events_path(show: "past")
      assert_select "[data-check-in-prompt]", 2
    end
  end

  test "no prompt before the window opens" do
    travel_to Time.zone.local(2026, 11, 7, 8, 0) do
      get my_events_path
      assert_select "[data-check-in-prompt]", count: 0
    end
  end
end
