# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-06: the decklist is a Moxfield link, the commander is picked from the list; players and staff both.
class CommanderEntryTest < ActionDispatch::IntegrationTest
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @participant = @tournament.event_participants.first
    ["Tymna the Weaver", "Kraum, Ludevic's Opus"].each { |name| CommanderCard.create!(name: name) }
    @user = @participant.player.user
    @user.update!(password: "password123")
  end

  test "a player saves a Moxfield link and two commanders from the event page" do
    sign_in(@user)
    get play_event_path(@tournament.slug)
    assert_select "form[data-decklist-form] [data-commander-fields] input[name='event_participant[commanders][]']",
                  count: 2
    # Owner, 2026-12-08: a note over the commanders, and the Moxfield box without "(optional)".
    assert_select "[data-commander-fields] [data-commander-note]",
                  text: "If you want to track your commanders, add them here."
    assert_select "form[data-decklist-form] input[placeholder='Moxfield link']"

    patch tournament_event_participant_path(@tournament, @participant),
          params: { event_participant: { decklist: "moxfield.com/decks/abc123",
                                         commanders: ["tymna the weaver", "Kraum, Ludevic's Opus"] } }

    assert_equal "https://moxfield.com/decks/abc123", @participant.reload.decklist
    assert_equal "Tymna the Weaver / Kraum, Ludevic's Opus", @participant.commander
    get play_event_path(@tournament.slug)
    assert_select "[data-commander-field='0'][value='Tymna the Weaver']"
    assert_select "[data-commander-field='1'][value=?]", "Kraum, Ludevic's Opus"
  end

  test "another site's link or an unknown commander is refused with the reason" do
    sign_in(@user)

    patch tournament_event_participant_path(@tournament, @participant),
          params: { event_participant: { decklist: "https://archidekt.com/decks/1" } }
    assert_equal I18n.t("activerecord.errors.models.event_participant.attributes.decklist.moxfield"), flash[:alert]

    patch tournament_event_participant_path(@tournament, @participant),
          params: { event_participant: { commanders: ["Blue Farm"] } }
    assert_match "Blue Farm", flash[:alert]
    assert_nil @participant.reload.decklist
    assert_nil @participant.commander
  end

  test "signing up with an unknown commander does not enrol" do
    newcomer = User.create!(name: "Newcomer", email_address: "newcomer-#{SecureRandom.hex(3)}@example.com",
                            password: "password123")
    @tournament.update!(maximum_participants: 8)
    sign_in(newcomer)

    get play_event_path(@tournament.slug)
    assert_select "[data-registration] input[name='event_participant[decklist]'][placeholder*=Moxfield]"
    assert_select "[data-registration] [data-decklist-later]", text: I18n.t("play.events.decklist_later")

    post tournament_event_participants_path(@tournament),
         params: { event_participant: { accepted_terms: "1", decklist: "", commanders: ["Blue Farm"] } }
    assert_match "Blue Farm", flash[:alert]
    assert_not @tournament.event_participants.exists?(player: newcomer.player)

    post tournament_event_participants_path(@tournament),
         params: { event_participant: { accepted_terms: "1", decklist: "", commanders: ["Tymna the Weaver", ""] } }
    assert_equal "Tymna the Weaver", @tournament.event_participants.find_by!(player: newcomer.player).commander
  end

  test "staff set a player's commander from the roster and see why a wrong one is refused" do
    sign_in(users(:organizer_user))

    patch organizer_tournament_event_participant_path(@tournament, @participant),
          params: { event_participant: { commanders: ["Tymna the Weaver"] } }
    assert_equal "Tymna the Weaver", @participant.reload.commander

    patch organizer_tournament_event_participant_path(@tournament, @participant),
          params: { event_participant: { decklist: "Kinnan" } }
    assert_equal I18n.t("activerecord.errors.models.event_participant.attributes.decklist.moxfield"), flash[:alert]
    assert_nil @participant.reload.decklist
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
