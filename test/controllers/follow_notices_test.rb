# frozen_string_literal: true

require "test_helper"

# Following an organizer, as the person sees it (owner, 2026-12-22): what the button promises and the notices.
class FollowNoticesTest < ActionDispatch::IntegrationTest
  include Collaborators

  setup do
    @fan = User.create!(name: "Fan", email_address: "fan@example.com", password: "password123")
    post session_path, params: { session: { email_address: @fan.email_address, password: "password123" } }
  end

  def event_of(organizer, **)
    TournamentBuilder.build(players: 0, organizer: organizer, state: :registration_open)
  end

  test "following an organizer says what comes, following a player does not" do
    organizer = other_organizer
    player = User.create!(name: "Ana", email_address: "ana@example.com", password: "password123", handle: "ana-x")
    get organizer_profile_path(organizer.user.handle, locale: :en)
    assert_select "[data-follow=on][title=?]", "Get a notice when they open a new event"
    post follow_path(organizer.user.handle, locale: :en)
    assert_equal "You now follow #{organizer.user.display_name}. Their new events will show here.", flash[:bell_notice]

    get profile_path(player.handle)
    assert_select "[data-follow=on][title]", count: 0
  end

  test "the notices name the organizers and open the event, without a question to the database for each" do
    events = [event_of(other_organizer), event_of(other_organizer)]
    partners = [other_organizer(name: "Partner"), other_organizer(name: "Partner")]
    collabs =
      events.zip(partners).map do |event, partner|
        event.event_organizer.update_columns(name: nil) # rubocop:disable Rails/SkipsModelValidations
        EventCollaboration.create!(event: event, event_organizer: partner, state: "accepted",
                                   responded_at: Time.current)
      end
    events.each { |event| Notification.create!(user: @fan, kind: "followed_event", subject: event) }
    collabs.each { |collab| Notification.create!(user: @fan, kind: "followed_event_together", subject: collab) }

    get notifications_path(locale: :en)
    assert_response :success
    event = events.first
    host = event.event_organizer.reload.name
    assert_select "a[href*=?]", play_event_path(event.slug), text: "#{host} opened a new event: #{event.name}."
    assert_select "a", text: "#{partners.first.name} is organizing #{event.name} with #{host}."

    event.update_columns(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
    get notifications_path(locale: :en)
    assert_select "#notifications_page a[href*=?]", play_event_path(event.slug), count: 0
  end
end
