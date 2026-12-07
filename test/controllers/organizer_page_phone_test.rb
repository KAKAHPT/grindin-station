# frozen_string_literal: true

require "test_helper"

# /o/:handle on a phone (owner, 2026-12-07): the three figures of an organizer and the events as a short list.
class OrganizerPagePhoneTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "Porto Grinders", email_address: "org-#{SecureRandom.hex(3)}@example.com",
                         password: "password123", handle: "porto-grinders-org")
    @organizer = EventOrganizer.create!(user: @user)
  end

  # Owner, 2026-12-07: organizers follow nobody, they are only followed. The page shows events, followers and
  # circuits, never "following".
  test "the organizer page shows events, followers and circuits, and no following count" do
    event("Stat Cup", starts: 2.days.from_now)

    get organizer_profile_path("porto-grinders-org")

    assert_response :success
    assert_select "[data-organizer-stats] [data-stat=events]", text: /1\s*Events/
    assert_select "[data-organizer-stats] [data-stat=followers]", text: /0\s*Followers/
    assert_select "[data-organizer-stats] [data-stat=circuits]", text: /0\s*Circuits/
    assert_select "[data-organizer-followers]", text: "0 followers"
    assert_select "[data-organizer-header]", text: /following/, count: 0
  end

  # Owner, 2026-12-07: on a phone the organizer's events are a list (small cover, name, date and place, an arrow),
  # one row per event linking to it; the tickets stay for larger screens.
  test "the organizer page carries a phone list of its events, each row linking to the event" do
    soon = event("Row Cup", starts: 2.days.from_now)

    get organizer_profile_path("porto-grinders-org")

    assert_select "[data-event-phone-list] a[data-event-phone-row][href=?]", play_event_path(soon.slug) do
      assert_select "[data-row-name]", text: "Row Cup"
      assert_select "[data-row-cover][style*=background-image]"
    end
    assert_select "[data-ticket-grid] .org-ev-grid"
  end

  private

  def event(name, starts:)
    tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    tournament.update_columns(name: name, slug: name.parameterize, start_time: starts, end_time: starts + 8.hours) # rubocop:disable Rails/SkipsModelValidations
    tournament
  end
end
