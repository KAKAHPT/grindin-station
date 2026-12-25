# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-10, on an iPhone: on the event page the You card's deck box (the deck menu, the link, the preview)
# took most of the screen. On a phone it folds into one line with a + that turns into a - when open, as on My events.
# On a computer a submitted deck folds the same way, as on My events (owner on staging, 2026-12-17); without a deck
# the box stays open there.
class YouDeckFoldTest < ApplicationSystemTestCase
  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = User.create!(name: "Deck Player", email_address: "deck-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    @user.decks.create!(moxfield_id: "jrEYWVwmNkmcu1ykoAIHBg", name: "4CP", state: "ready",
                        data: decks(:four_c_p).data, imported_at: 1.hour.ago)
    Registrations::Enroll.call(event: @event, player: @user.player)
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  test "on a phone the deck box folds behind a line with a +, which opens and closes it" do
    use_phone_viewport
    sign_in_as @user
    visit play_event_path(@event.slug)
    within "[data-you]" do
      assert_selector "[data-you-deck-summary]", text: I18n.t("decks.picker.label")
      assert_no_selector "select[name='event_participant[deck_id]']"
      find("[data-you-deck-summary]").click
      assert_selector "select[name='event_participant[deck_id]']"
      find("[data-you-deck-summary]").click
      assert_no_selector "select[name='event_participant[deck_id]']"
    end
  end

  # "Decklist submitted" is said once, in the states above it (owner, 2026-12-24).
  test "a submitted deck: the line has only the deck's name" do
    entry = @event.event_participants.find_by!(player: @user.player)
    entry.update!(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg",
                  deck_snapshot: decks(:four_c_p).data.merge("name" => "4CP"), deck_snapshot_at: 1.hour.ago)
    use_phone_viewport
    sign_in_as @user
    visit play_event_path(@event.slug)
    assert_selector "[data-you] [data-decklist-submitted]", text: I18n.t("play.events.decklist_submitted")
    assert_no_selector "[data-you-deck-summary]", text: I18n.t("play.events.decklist_submitted")
    assert_equal "4CP", find("[data-you-deck-summary] .me-deck-name").text
  end

  test "without the Moxfield import the one decklist field stays in sight on a phone" do
    ENV["MOXFIELD_USER_AGENT"] = nil
    use_phone_viewport
    sign_in_as @user
    visit play_event_path(@event.slug)
    within "[data-you]" do
      assert_no_selector "[data-you-deck-summary]"
      assert_field "Your decklist"
    end
  end

  test "on a computer, without a deck, the deck box stays open, without the line" do
    sign_in_as @user
    visit play_event_path(@event.slug)
    within "[data-you]" do
      assert_no_selector "[data-you-deck-summary]"
      assert_selector "select[name='event_participant[deck_id]']"
    end
  end

  test "on a computer a submitted deck folds behind the line with a +, which opens and closes it" do
    entry = @event.event_participants.find_by!(player: @user.player)
    entry.update!(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg",
                  deck_snapshot: decks(:four_c_p).data.merge("name" => "4CP"), deck_snapshot_at: 1.hour.ago)
    sign_in_as @user
    visit play_event_path(@event.slug)
    within "[data-you]" do
      assert_selector "[data-you-deck-summary]", text: "4CP"
      assert_no_selector "select[name='event_participant[deck_id]']"
      find("[data-you-deck-summary]").click
      assert_selector "select[name='event_participant[deck_id]']"
      find("[data-you-deck-summary]").click
      assert_no_selector "select[name='event_participant[deck_id]']"
    end
  end
end
