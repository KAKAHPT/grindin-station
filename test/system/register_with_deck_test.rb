# frozen_string_literal: true

require "application_system_test_case"

class RegisterWithDeckTest < ApplicationSystemTestCase
  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = User.create!(name: "Deck Player", email_address: "deck-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    @deck = @user.decks.create!(moxfield_id: "jrEYWVwmNkmcu1ykoAIHBg", name: "4CP", state: "ready",
                                data: decks(:four_c_p).data, imported_at: 1.hour.ago)
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  test "pick a deck, see its preview and the notes, register with the frozen copy" do
    sign_in_as @user
    visit play_event_path(@event.slug)
    within "[data-registration]" do
      assert_selector "[data-deck-note]", text: I18n.t("decks.note.judges")
      assert_selector "[data-deck-confirm]", text: I18n.t("decks.confirm")
      find("select[name='event_participant[deck_id]']").select("4CP · Kraum, Ludevic's Opus / Tymna the Weaver")
      within "[data-deck-preview=ready]" do
        assert_text "4CP"
        assert_selector "img.deck-pip", count: 4
        assert_selector "[data-deck-updated=fresh]"
      end
      check EventParticipant.human_attribute_name(:accepted_terms)
      click_button I18n.t("play.events.enrol")
    end
    assert_selector "[data-you-state]"
    # "Decklist submitted" in the same soft green as "You are registered" (owner, 2026-12-09).
    green =
      lambda { |chip|
        page.evaluate_script("getComputedStyle(document.querySelector('[data-you] #{chip} > span')).color")
      }
    assert_equal green.call("[data-you-state]"), green.call("[data-decklist-submitted]")
    entry = @event.event_participants.find_by!(player: @user.player)
    assert_equal "4CP", entry.deck_snapshot["name"]
  end

  # Owner, 2026-12-10: "re-import" misled; a Refresh only changes My decks, the event keeps its copy until Save. The
  # box says so and names the version the event holds under the deck.
  test "a registered player reads Refresh then Save, and which version the event holds" do
    entry = Registrations::Enroll.call(event: @event, player: @user.player)
    entry = @event.event_participants.find_by!(player: @user.player) unless entry.is_a?(EventParticipant)
    entry.freeze_deck(@deck)
    entry.update!(deck_snapshot_at: Time.zone.local(2026, 12, 10, 8, 21))
    sign_in_as @user
    visit play_event_path(@event.slug)
    within "[data-you]" do
      assert_selector "[data-deck-confirm]", text: I18n.t("decks.confirm")
      assert_includes I18n.t("decks.confirm"), "Refresh"
      assert_selector "[data-deck-preview=ready]"
      assert_selector "[data-deck-registered]", text: I18n.t("decks.registered_version", date: "10 Dec 2026, 08:21")
    end
  end

  # Owner, 2026-12-09, in Chrome: "Paste a Moxfield link" was light grey on the white field and could not be read.
  test "the paste field's hint is a dark grey on its white field" do
    sign_in_as @user
    visit play_event_path(@event.slug)
    field = "[data-registration] [data-deck-picker-target=link]".to_json
    colours = page.evaluate_script(<<~JS)
      (() => { const f = document.querySelector(#{field});
               return [getComputedStyle(f).backgroundColor, getComputedStyle(f, "::placeholder").color]; })()
    JS
    assert_equal ["rgb(255, 255, 255)", "rgb(107, 115, 125)"], colours
  end
end
