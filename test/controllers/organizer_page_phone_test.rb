# frozen_string_literal: true

require "test_helper"

# /o/:handle (owner, 2026-12-07 and 2026-12-27): an organizer's figures in words, their name said once, and the events
# as a short list on a phone.
class OrganizerPagePhoneTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "Porto Grinders", email_address: "org-#{SecureRandom.hex(3)}@example.com",
                         password: "password123", handle: "porto-grinders-org")
    @organizer = EventOrganizer.create!(user: @user)
  end

  # Owner, 2026-12-07: organizers follow nobody, they are only followed. The page shows events, circuits and
  # followers, never "following"; since 2026-12-27 in one line of words, what is zero left out.
  test "the organizer page says events, circuits and followers in one line, without the zeros" do
    event("Stat Cup", starts: 2.days.from_now)

    get organizer_profile_path("porto-grinders-org")

    assert_response :success
    assert_select "[data-organizer-stats]", text: "1 event"
    assert_select "[data-organizer-stats] b", text: "1"

    Circuit.create!(name: "Liga Porto", event_organizer: @organizer)
    2.times { |n| Follow.create!(follower: users(%i[player_one player_two][n]), followed: @user) }
    get organizer_profile_path("porto-grinders-org")
    assert_equal "1 event · 1 circuit · 2 followers", css_select("[data-organizer-stats]").first.text.squish
    assert_select "[data-organizer-header]", text: /following/, count: 0
  end

  # Owner, 2026-12-27: on the organizer's own page their name is not said again on each ticket, row and circuit; an
  # event of somebody else they organize together still says whose it is.
  test "the organizer's own events and circuits do not repeat their name, a shared event says whose it is" do
    other = User.create!(name: "Madrid Mana", email_address: "org2-#{SecureRandom.hex(3)}@example.com",
                         password: "password123", handle: "madrid-mana-org")
    owner = EventOrganizer.create!(user: other)
    shared = TournamentBuilder.build(players: 2, organizer: owner, state: :registration_open)
    EventCollaboration.create!(event: shared, event_organizer: @organizer, state: "accepted")
    own = event("Own Cup", starts: 2.days.from_now)
    Circuit.create!(name: "Liga Porto", event_organizer: @organizer)

    %w[grid list].each do |view|
      get organizer_profile_path("porto-grinders-org", view: view)
      assert_select "[data-upcoming-event='#{own.slug}'] .lp-evr-org", count: 0
      assert_select "[data-upcoming-event='#{shared.slug}'] .lp-evr-org", text: /Madrid Mana/
      assert_select "[data-organizer-circuits] .circuit-card .cc-org", count: 0
      assert_select "[data-organizer-circuits] .cc-figs", count: 0
    end

    get events_path(view: "grid")
    assert_select "[data-upcoming-event='#{own.slug}'] .lp-evr-org", text: /Porto Grinders/
    get circuits_path
    assert_select ".circuit-card .cc-org", text: /Porto Grinders/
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
