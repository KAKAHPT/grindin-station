# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-08: a player who saves their decklist, or cancels their registration, is told for a few seconds
# under the bell, not by a banner over the page; the notice is never stored as a notification.
class DecklistBellNoticeTest < ActionDispatch::IntegrationTest
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @participant = @tournament.event_participants.first
    @user = @participant.player.user
    @user.update!(password: "password123")
    sign_in(@user)
  end

  test "saving the decklist puts a short notice under the bell, not a banner" do
    assert_no_difference -> { Notification.count } do
      patch tournament_event_participant_path(@tournament, @participant),
            params: { event_participant: { decklist: "https://moxfield.com/decks/kinnan" } }
    end

    assert_equal "#{@tournament.name}: decklist saved", flash[:bell_notice]
    assert_nil flash[:notice]

    follow_redirect! while response.redirect?
    assert_select ".notif [data-bell-notice][data-controller=flash]", text: "#{@tournament.name}: decklist saved"
    assert_select "[data-flash]", count: 0
  end

  test "from My events the notice follows the player back there" do
    patch tournament_event_participant_path(@tournament, @participant, from: "my_events"),
          params: { event_participant: { decklist: "https://moxfield.com/decks/kinnan" } }

    assert_redirected_to my_events_path
    follow_redirect!
    assert_select "[data-bell-notice]", text: "#{@tournament.name}: decklist saved"
    assert_select "#flash-notice", count: 0
  end

  test "cancelling the registration is told under the bell, not in a banner" do
    assert_no_difference -> { Notification.count } do
      delete tournament_event_participant_path(@tournament, @participant)
    end

    assert_equal "#{@tournament.name}: registration canceled", flash[:bell_notice]
    assert_nil flash[:notice]
    follow_redirect! while response.redirect?
    assert_select "[data-bell-notice]", text: "#{@tournament.name}: registration canceled"
    assert_select "[data-flash]", count: 0
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    follow_redirect! # its "signed in" notice is spent before the tests' own requests
  end
end
