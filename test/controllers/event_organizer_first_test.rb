# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-13 (later): the page first says who runs it (the Organizer card), then the player's own part (You, the
# league's registration box). Since 2026-12-24 a tournament's Registration card comes before the Organizer
# (event_ticket_look_test), and since 2026-12-25 a league's too. On a phone a registered player reads You first
# (play_event_phone_test).
class EventOrganizerFirstTest < ActionDispatch::IntegrationTest
  setup do
    @organizer = event_organizers(:standard_organizer)
    @user = User.create!(name: "Ordem Jogadora", email_address: "ordem-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
  end

  test "a registered player reads the organizer before the You card" do
    tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    Registrations::Enroll.call(event: tournament, player: @user.player)
    sign_in

    get play_event_path(tournament.slug)

    html = response.body
    assert_operator html.index("data-event-organizer-card"), :<, html.index("<section id=\"you\"")
  end

  test "the league page shows the registration box before its organizer" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open)

    get league_path(league)

    assert_select "[data-event-organizer-card] [data-event-organizer-name]", text: @organizer.name
    html = response.body
    assert_operator html.index("data-league-registration"), :<, html.index("data-event-organizer-card")
  end

  test "a registered league player reads their registration box before the organizer" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    Registrations::Enroll.call(event: league, player: @user.player)
    sign_in

    get league_path(league, tab: "about")

    assert_select "[data-event-organizer-card]", count: 1
    html = response.body
    assert_operator html.index("data-league-registration"), :<, html.index("data-event-organizer-card")
  end

  private

  def sign_in
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end
end
