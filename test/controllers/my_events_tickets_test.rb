# frozen_string_literal: true

require "test_helper"

# What the player's own tickets on /my-events leave out, against the public /events list.
class MyEventsTicketsTest < ActionDispatch::IntegrationTest
  setup do
    @mine = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    @user = User.create!(name: "Fresh Player", email_address: "fresh@example.com", password: "password123")
    Registrations::Enroll.call(event: @mine, player: @user.player)
  end

  test "the player's own tickets leave out the rounds and the top cut (the event page has them)" do
    @mine.update_columns(swiss_rounds_count: 3, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    get my_events_path

    assert_response :success
    assert_select "[data-ticket-grid] .lp-evr-m", text: /cEDH/
    assert_select "[data-ticket-grid] .lp-evr-m", text: /Top 4|Swiss rounds/i, count: 0

    get events_path
    assert_select ".lp-evr-m", text: /Top 4/
  end
end
