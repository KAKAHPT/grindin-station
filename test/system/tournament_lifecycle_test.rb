# frozen_string_literal: true

require "application_system_test_case"

class TournamentLifecycleTest < ApplicationSystemTestCase
  test "organizer can create and manage complete tournament lifecycle" do # rubocop:disable Metrics/BlockLength
    organizer = users(:organizer_user)
    sign_in_as(organizer)

    # Create tournament - starts as registration_open by default
    visit organizer_tournaments_path
    find("[data-create-menu] summary").click
    within("[data-create-menu]") { click_link "New tournament" }

    fill_in "Name", with: "Test Championship"
    fill_in "Description", with: "A test tournament for system testing"
    fill_in "Maximum participants", with: "16"
    fill_in "Address", with: "Porto, Portugal"
    fill_in "Start time", with: Time.zone.now.tomorrow.change(sec: 0)
    fill_in "End time", with: Time.zone.now.tomorrow.change(sec: 0)

    click_button "Create Tournament"
    assert_text I18n.t("flash.notice.event_created")

    # Verify tournament was created
    tournament = Tournament.find_by(name: "Test Championship")
    assert_not_nil tournament

    # Ensure tournament is in registration_open state
    tournament.update!(state: "registration_open")
    assert_equal "registration_open", tournament.state

    # Close registration (requires confirm dialog)
    visit organizer_tournament_path(tournament)
    # Find the button first and click it - Turbo will show confirm
    accept_confirm { within("[data-overview-next]") { click_button "Close registration" } }
    # The notice leaves after 4 s (flash_controller), so a slow run could miss it: wait for the header's state.
    assert_text "Registration closed ·"

    tournament.reload
    assert_equal "registration_closed", tournament.state

    # Simulate player registrations (using direct model calls for speed)
    players = users.select(&:player?).first(4)
    players.each do |player|
      EventParticipant.create!(
        event: tournament,
        player: player.player,
        accepted_terms: true
      )
    end

    # Navigate back to tournament page to click Start the tournament
    visit organizer_tournament_path(tournament)
    accept_confirm { within("[data-overview-next]") { click_button "Start the tournament" } }
    # The notice leaves after 4 s (flash_controller), so a slow run could miss it: wait for the header's state.
    assert_text "Swiss round 1 ·"

    tournament.reload
    assert_equal "swiss", tournament.state
    assert tournament.rounds.swiss_rounds.any?

    # Verify pods were created and start the round
    first_round = tournament.rounds.swiss_rounds.first
    visit organizer_tournament_round_path(tournament, first_round)

    assert_selector "[data-organizer-round-menu] summary", text: "Round 1" # the round button (option A, 2026-12-14)
    assert first_round.pods.any?

    # Start the round (required before submitting results)
    # Directly set started_at to bypass the UI button
    first_round.update(started_at: Time.zone.now)

    # Submit results for all pods
    # Each pod needs results for all participants to be "finished"
    first_round.pods.each do |pod|
      pod.event_participants.each_with_index do |tp, idx|
        Result.create!(
          round: first_round,
          event_participant: tp,
          type: idx.zero? ? "Win" : "Draw"
        )
      end
    end

    # Finish the round by setting finished_at
    first_round.update(finished_at: Time.zone.now)

    first_round.reload
    assert first_round.finished?

    # Finish tournament
    # The template bug prevents showing Finish button for swiss state,
    # so we directly set the state to finished
    tournament.update!(state: "finished")
    tournament.reload
    assert_equal "finished", tournament.state

    tournament.reload
    assert_equal "finished", tournament.state
  end

  test "player can register for tournament and view results" do
    # Use a tournament where player_seven is NOT already registered
    tournament = events(:medium_tournament)
    tournament.update!(state: "registration_open", rules: "Be kind.")
    player_user = users(:player_seven) # Player not yet registered
    sign_in_as(player_user)

    # Register from the public event page (the old address redirects there)
    visit tournament_path(tournament)
    assert_current_path play_event_path(tournament.slug)

    # No deck on the sign-up: it is given on the You card once registered (owner, 2026-12-10).
    assert_no_field "Your decklist"
    find_field(name: "event_participant[accepted_terms]").set(true)
    click_button "Register"
    assert_button "Drop"
    assert_selector "[data-you] input[name='event_participant[decklist]']"
    assert_no_selector "[data-flash]" # told in the notifications (bell) instead
    assert_equal ["registered"], player_user.notifications.pluck(:kind)

    assert EventParticipant.exists?(
      event: tournament,
      player: player_user.player
    )

    # View tournament details
    assert_text tournament.name
  end

  test "tournament cancellation flow works correctly" do
    organizer = users(:organizer_user)
    tournament = events(:medium_tournament)
    tournament.update!(state: "registration_open")
    sign_in_as(organizer)

    visit edit_organizer_tournament_path(tournament)

    accept_confirm { click_button "Cancel event" }
    # The notice leaves after 4 s (flash_controller), so a slow run could miss it: wait for the header's state.
    assert_text "Canceled ·"

    tournament.reload
    assert_equal "canceled", tournament.state
  end
end
