# frozen_string_literal: true

require "test_helper"

# The old player page "Are you sure you want to Sign up for …" (a decklist field and Commander / Partner typed by hand)
# no longer opens (owner, 2026-12-13): nothing linked to it, and it showed the layout from before the You card. Its
# address takes the player to the event page: the registration card to sign up, the You card for the deck.
class OldPlayerFormGoneTest < ActionDispatch::IntegrationTest
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @participant = @tournament.event_participants.first
    user = @participant.player.user
    user.update!(password: "password123")
    sign_in(user)
  end

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  test "the old sign-up page goes to the event page" do
    get new_tournament_event_participant_path(@tournament)
    assert_redirected_to play_event_path(@tournament.slug)
  end

  test "the old edit page goes to the You card" do
    get edit_tournament_event_participant_path(@tournament, @participant)
    assert_redirected_to play_event_path(@tournament.slug, anchor: "you")
  end
end
