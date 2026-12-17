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

  # Register first, then the deck on the You card (owner, 2026-12-10: no deck box before registering).
  test "register, then pick a deck, see its preview and the notes, save the frozen copy" do
    sign_in_as @user
    visit play_event_path(@event.slug)
    register_without_deck
    within "[data-you]" do
      assert_selector "[data-deck-note]", text: I18n.t("decks.note.judges")
      assert_selector "[data-deck-confirm]", text: I18n.t("decks.confirm")
      find("select[name='event_participant[deck_id]']").select("4CP · Kraum, Ludevic's Opus / Tymna the Weaver")
      within "[data-deck-preview=ready]" do
        assert_text "4CP"
        assert_selector "img.deck-pip", count: 4
        assert_selector "[data-deck-updated=fresh]"
      end
      click_button I18n.t("play.events.save")
    end
    assert_selector "[data-you] [data-decklist-submitted]"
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
      find("[data-you-deck-summary]").click # a submitted deck folds behind its + (owner on staging, 2026-12-17)
      assert_selector "[data-deck-confirm]", text: I18n.t("decks.confirm")
      assert_includes I18n.t("decks.confirm"), "Refresh"
      assert_selector "[data-deck-preview=ready]"
      assert_selector "[data-deck-registered]", text: I18n.t("decks.registered_version", date: "10 Dec 2026, 08:21")
    end
    # In orange, so it is noticed (owner, 2026-12-10).
    assert_equal "rgb(255, 189, 122)",
                 page.evaluate_script("getComputedStyle(document.querySelector('[data-deck-registered]')).color")
  end

  # Owner, 2026-12-09, in Chrome: "Paste a Moxfield link" was light grey on the white field and could not be read.
  # New look (owner's pick C for decklists, 2026-12-12): the field is dark, so the hint is a light grey on it.
  test "the paste field's hint is a light grey on its dark field" do
    Registrations::Enroll.call(event: @event, player: @user.player)
    sign_in_as @user
    visit play_event_path(@event.slug)
    field = "[data-you] [data-deck-picker-target=link]".to_json
    colours = page.evaluate_script(<<~JS)
      (() => { const f = document.querySelector(#{field});
               return [getComputedStyle(f).backgroundColor, getComputedStyle(f, "::placeholder").color]; })()
    JS
    assert_equal ["rgba(255, 255, 255, 0.06)", "rgb(154, 163, 173)"], colours
  end

  # Owner, 2026-12-10: going from My table to the event page, the registered deck flashed. The page came with the
  # plain frozen copy and then fetched the preview from My decks into its place (art, counts, buttons: another size);
  # coming back, Turbo's stored page showed the preview first, so it went preview, copy, preview. The page now comes
  # with the preview already in the box and fetches nothing, and Refresh still redraws it.
  test "a registered deck from My decks is drawn once, with nothing fetched afterwards" do
    entry = Registrations::Enroll.call(event: @event, player: @user.player)
    entry = @event.event_participants.find_by!(player: @user.player) unless entry.is_a?(EventParticipant)
    entry.freeze_deck(@deck)
    entry.save!
    sign_in_as @user
    visit play_me_path(@event.slug)
    count_deck_redraws
    find("[data-play-tab-row] a", text: I18n.t("play.nav.event")).click
    within "[data-you]" do
      find("[data-you-deck-summary]").click
      assert_selector "[data-deck-preview=ready]"
      assert_no_selector "[data-deck-copy]"
      assert_no_selector "turbo-frame[src]"
    end
    assert_equal 0, deck_redraws, "the deck box was redrawn after the page"

    within("[data-you]") { click_button I18n.t("decks.refresh") }
    assert_selector "[data-you] turbo-frame[src*='#{@deck.id}']" # Refresh gives the frame the deck's preview
    # Refresh redraws the preview (the frame renders a moment after its src is set).
    page.document.synchronize { raise Capybara::ExpectationNotMet, "not redrawn" if deck_redraws.zero? }
  end

  private

  # Counts from now on every time a deck box's frame draws something new into the page.
  def count_deck_redraws
    page.execute_script(<<~JS)
      window.__deckSwaps = 0;
      document.addEventListener("turbo:before-frame-render", (e) => {
        if (e.target.id.startsWith("deck_preview_")) window.__deckSwaps++;
      });
    JS
  end

  def deck_redraws = page.evaluate_script("window.__deckSwaps")

  def register_without_deck
    within "[data-registration]" do
      assert_no_selector "[data-deck-pick]"
      check EventParticipant.human_attribute_name(:accepted_terms)
      click_button I18n.t("play.events.enrol")
    end
  end
end
