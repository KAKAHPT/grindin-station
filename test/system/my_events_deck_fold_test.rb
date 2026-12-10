# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-09, on a phone: a submitted deck filled the /my-events ticket (preview, Open on Moxfield, Save) and it
# was hard to tell one event from the next. With a decklist, the phone shows one line "Decklist submitted" with a +
# that opens the box; without one the box stays open to submit it. Computers fold the same way since 2026-12-10.
class MyEventsDeckFoldTest < ApplicationSystemTestCase
  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @user = users(:player_one)
    @entry = @tournament.event_participants.first
    @entry.update!(player: @user.player)
    @ticket = "[data-upcoming-event='#{@tournament.slug}']"
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  def submit_deck
    @entry.update_columns(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg", # rubocop:disable Rails/SkipsModelValidations
                          deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 1.day.ago)
  end

  test "on a phone a submitted deck is one line with a + that opens the box" do
    submit_deck
    use_phone_viewport
    sign_in_as(@user)
    visit my_events_path(view: "grid")

    within @ticket do
      assert_selector "[data-my-deck-summary]", text: "Decklist submitted"
      assert_selector "[data-my-deck-summary]", text: "4CP"
      assert_no_selector "[data-my-decklist-form]", visible: :visible
      find("[data-my-deck-summary]").click
      assert_selector "[data-my-decklist-form]", visible: :visible
      assert_button "Save"
      # The line is the title: no second "Decklist" label over "Your deck".
      assert_no_selector "[data-my-decklist]", visible: :visible
      # Owner, 2026-12-09: Save in the middle of the box.
      centres = evaluate_script(<<~JS)
        (() => {
          const form = document.querySelector("#{@ticket} [data-my-decklist-form]").getBoundingClientRect();
          const save = document.querySelector("#{@ticket} [data-my-decklist-form] > button[type=submit]").getBoundingClientRect();
          return [form.left + form.width / 2, save.left + save.width / 2];
        })()
      JS
      assert_in_delta centres.first, centres.last, 2, "Save is centred"
    end
  end

  test "on a phone without a decklist the box is open to submit it" do
    use_phone_viewport
    sign_in_as(@user)
    visit my_events_path(view: "grid")

    within @ticket do
      assert_no_selector "[data-my-deck-summary]"
      assert_selector "[data-my-decklist-form]", visible: :visible
    end
  end

  # Owner, 2026-12-10: on a computer too the open box (deck, commanders) took too much room.
  test "on a computer a submitted deck folds into one line with a + too" do
    submit_deck
    sign_in_as(@user)
    visit my_events_path(view: "grid")

    within @ticket do
      assert_selector "[data-my-deck-summary]", text: "Decklist submitted"
      assert_no_selector "[data-my-decklist-form]", visible: :visible
      find("[data-my-deck-summary]").click
      assert_selector "[data-my-decklist-form]", visible: :visible
      assert_no_selector "[data-my-decklist]", visible: :visible
      find("[data-my-deck-summary]").click
      assert_no_selector "[data-my-decklist-form]", visible: :visible
    end
  end

  # Owner, 2026-12-09: the league tickets fold the same way, with the + that turns into a - when open.
  test "on a phone a league's submitted deck folds into one line with a + too" do
    league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                 state: :registration_open, start_time: 2.days.from_now, end_time: 1.month.from_now)
    league.event_participants.first.update_columns( # rubocop:disable Rails/SkipsModelValidations
      player_id: @user.player.id, decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg",
      deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 1.day.ago
    )
    use_phone_viewport
    sign_in_as(@user)
    visit my_events_path(view: "grid")

    within "[data-upcoming-event='#{league.slug}']" do
      assert_selector "[data-my-deck-summary]", text: "Decklist submitted"
      assert_no_selector "[data-my-decklist-form]", visible: :visible
      find("[data-my-deck-summary]").click
      assert_selector "[data-my-decklist-form]", visible: :visible
      find("[data-my-deck-summary]").click
      assert_no_selector "[data-my-decklist-form]", visible: :visible
    end
  end

  test "on a computer a running league's live card opens and closes its decklist with the + and -" do
    league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer))
    league.event_participants.first.update_columns( # rubocop:disable Rails/SkipsModelValidations
      player_id: @user.player.id, decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg",
      deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 1.day.ago
    )
    sign_in_as(@user)
    visit my_events_path

    within "[data-my-live='#{league.slug}']" do
      assert_selector "[data-my-deck-summary]", text: "Decklist submitted"
      assert_selector "[data-my-deck-summary]", text: "4CP"
      assert_no_selector "[data-my-decklist-form]", visible: :visible
      find("[data-my-deck-summary]").click
      assert_selector "[data-my-decklist-form]", visible: :visible
      find("[data-my-deck-summary]").click
      assert_no_selector "[data-my-decklist-form]", visible: :visible
    end
  end
end
