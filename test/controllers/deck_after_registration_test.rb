# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-10: the deck box shows only once the player is in the event. Someone not registered sees Register
# (or Join waiting list) and nothing about decks; someone on the waiting list neither; once enrolled (also when taken
# off the waiting list) the You card and the /my-events ticket offer it. An event that requires a decklist asks for
# it before check-in, no longer at registration.
class DeckAfterRegistrationTest < ActionDispatch::IntegrationTest
  DECK_FIELDS = "[data-deck-pick], input[name='event_participant[decklist]']"

  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @tournament.update!(start_time: Time.zone.local(2026, 11, 7, 14, 0), check_in_opens_hours_before: 3,
                        end_time: Time.zone.local(2026, 11, 7, 22, 0), maximum_participants: 8)
    @me = @tournament.event_participants.order(:created_at).first
    @newcomer = User.create!(name: "Newcomer", email_address: "newcomer-#{SecureRandom.hex(3)}@example.com",
                             password: "password123")
  end

  test "someone not registered sees Register and no deck box" do
    travel_to Time.zone.local(2026, 11, 6, 12, 0)
    sign_in_as(@newcomer)
    get play_event_path(@tournament.slug)

    assert_select "[data-registration] form button", text: I18n.t("play.events.enrol")
    assert_select "[data-registration] #{DECK_FIELDS}", count: 0
  end

  test "with the event full the waiting list button shows, without a deck box" do
    travel_to Time.zone.local(2026, 11, 6, 12, 0)
    @tournament.update!(maximum_participants: 4, waitlist_enabled: true)
    sign_in_as(@newcomer)
    get play_event_path(@tournament.slug)

    assert_select "[data-registration] form button", text: I18n.t("play.events.join_waitlist")
    assert_select "[data-registration] #{DECK_FIELDS}", count: 0
  end

  test "an enrolled player gets the deck box on the You card" do
    sign_in_as(@me.player.user)
    get play_event_path(@tournament.slug)

    assert_select "[data-you] form[data-decklist-form]", count: 1
  end

  test "a player on the waiting list gets no deck box until taken off it" do
    @me.update!(waitlisted: true, waitlist_position: 1)
    sign_in_as(@me.player.user)
    get play_event_path(@tournament.slug)
    assert_select "[data-you] [data-you-state]"
    assert_select "[data-you] form[data-decklist-form]", count: 0
    assert_select "[data-you] #{DECK_FIELDS}", count: 0

    @tournament.promote_from_waitlist!(@me)
    get play_event_path(@tournament.slug)
    assert_select "[data-you] form[data-decklist-form]", count: 1
  end

  test "the /my-events ticket offers the deck only to an enrolled player" do
    @me.update!(waitlisted: true, waitlist_position: 1)
    sign_in_as(@me.player.user)
    travel_to Time.zone.local(2026, 11, 6, 12, 0) do
      get my_events_path(view: "grid")
      assert_select "[data-my-panel]"
      assert_select "[data-my-deck='#{@tournament.slug}']", count: 0

      @tournament.promote_from_waitlist!(@me)
      get my_events_path(view: "grid")
      assert_select "[data-my-deck='#{@tournament.slug}']", count: 1
    end
  end

  test "a required decklist no longer stops registration" do
    travel_to Time.zone.local(2026, 11, 6, 12, 0)
    @tournament.update!(decklist_required: true)
    sign_in_as(@newcomer)
    post tournament_event_participants_path(@tournament),
         params: { event_participant: { accepted_terms: "1", decklist: "" } }

    assert_redirected_to @tournament
    assert @tournament.event_participants.exists?(player: @newcomer.player)
  end

  test "with a required decklist check-in waits for the deck" do
    @tournament.update!(decklist_required: true)
    @me.update!(decklist: nil)
    sign_in_as(@me.player.user)
    travel_to Time.zone.local(2026, 11, 7, 12, 0) do
      get play_event_path(@tournament.slug)
      assert_select "[data-you] form[data-check-in]", count: 0
      assert_select "[data-you] [data-check-in-needs-deck]", text: I18n.t("play.events.check_in_needs_deck")

      patch check_in_tournament_event_participants_path(@tournament)
      assert_equal I18n.t("flash.alert.check_in_needs_deck"), flash[:alert]
      assert_not @me.reload.checked_in?

      @me.update!(decklist: "https://moxfield.com/decks/abc")
      patch check_in_tournament_event_participants_path(@tournament)
      assert @me.reload.checked_in?
    end
  end

  test "a league sign-up has no deck fields; a registered player gets them, not one on the waiting list" do
    league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)
    sign_in_as(@newcomer)
    get league_path(league)
    assert_select "[data-league-registration] [data-registration=open]"
    assert_select "[data-league-registration] [data-league-deck]", count: 0

    entry = league.event_participants.order(:created_at).first
    sign_in_as(entry.player.user)
    get league_path(league)
    assert_select "[data-league-registration] [data-league-deck]"

    entry.update!(waitlisted: true, waitlist_position: 1)
    get league_path(league)
    assert_select "[data-league-registration] [data-league-deck]", count: 0
  end

  private

  def sign_in_as(user)
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
