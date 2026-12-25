# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-09, in Chrome: the You box showed "Your decklist" and, right under it, the deck box's "Your deck".
# With the Moxfield import on, only the deck box's title stays.
class YouBoxDeckTitleTest < ActionDispatch::IntegrationTest
  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = User.create!(name: "Deck Player", email_address: "deck-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    post tournament_event_participants_path(@event), params: { event_participant: { accepted_terms: "1" } }
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  test "with the import on the You box has one deck title" do
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    get play_event_path(@event.slug)
    assert_select "[data-you] .deck-box-label", text: I18n.t("decks.picker.label"), count: 1
    assert_select "[data-you] label", text: I18n.t("play.events.your_decklist"), count: 0
  end

  test "with the import off the You box keeps its decklist title" do
    ENV.delete("MOXFIELD_USER_AGENT")
    get play_event_path(@event.slug)
    assert_select "[data-you] label", text: I18n.t("play.events.your_decklist"), count: 1
  end

  # Owner, 2026-12-09: a green "Decklist submitted" beside "Registered" once the decklist is saved.
  test "the You box says the decklist was submitted only once there is one" do
    get play_event_path(@event.slug)
    assert_select "[data-you] [data-decklist-submitted]", count: 0
    entry = @event.event_participants.find_by!(player: @user.player)
    entry.update!(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg")
    get play_event_path(@event.slug)
    assert_select "[data-you] [data-decklist-submitted]", text: I18n.t("play.events.decklist_submitted"), count: 1
    assert_select "[data-you-states] p", text: "Registered · Decklist submitted"
  end
end
