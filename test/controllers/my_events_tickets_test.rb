# frozen_string_literal: true

require "test_helper"

# The player's own tickets on /my-events (Grid view): their actions, and what they leave out against /events.
class MyEventsTicketsTest < ActionDispatch::IntegrationTest
  setup do
    @mine = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    @user = User.create!(name: "Fresh Player", email_address: "fresh@example.com", password: "password123")
    Registrations::Enroll.call(event: @mine, player: @user.player)
  end

  test "in the grid each ticket carries the player's decklist and Drop, never Register" do
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    get my_events_path(view: "grid")

    assert_select "[data-ticket-grid] a[href=?]", play_event_path(@mine.slug)
    assert_select "[data-ticket-grid] [data-register]", count: 0
    assert_select "[data-my-decklist]", text: I18n.t("my_events.add_decklist")
    assert_select "form[action=?] [data-my-drop]",
                  tournament_event_participant_path(@mine, @mine.event_participants.find_by!(player: @user.player))
  end

  # Owner, 2026-12-10: on /my-events the tickets stay still under the mouse (their buttons were hard to click while
  # the ticket leaned); /events keeps the lean.
  test "the player's own tickets do not lean towards the mouse; the events page's do" do
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    get my_events_path(view: "grid")

    assert_select "[data-ticket-grid] article.lp-evr"
    assert_select "[data-ticket-grid] article.lp-evr[data-controller~=tilt]", count: 0

    get events_path
    assert_select "article.lp-evr[data-controller~=tilt]"
  end

  test "the player's own tickets leave out the rounds and the top cut (the event page has them)" do
    @mine.update_columns(swiss_rounds_count: 3, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    get my_events_path(view: "grid")

    assert_response :success
    assert_select "[data-ticket-grid] .lp-evr-m", text: /cEDH/
    assert_select "[data-ticket-grid] .lp-evr-m", text: /Top 4|Swiss rounds/i, count: 0

    get events_path
    assert_select ".lp-evr-m", text: /Top 4/
  end
end
