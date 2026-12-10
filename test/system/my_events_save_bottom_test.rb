# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-09: on a computer the decklist's Save sits at the bottom of every /my-events ticket, right above the
# registered count, so the Save buttons of a row line up whatever each ticket holds (a deck shown or not).
class MyEventsSaveBottomTest < ApplicationSystemTestCase
  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @user = users(:player_one)
    organizer = event_organizers(:standard_organizer)
    @with_deck = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
    @without = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
    @with_deck.event_participants.first.update_columns( # rubocop:disable Rails/SkipsModelValidations
      player_id: @user.player.id, decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg",
      deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 1.day.ago
    )
    @without.event_participants.first.update_columns(player_id: @user.player.id) # rubocop:disable Rails/SkipsModelValidations
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  test "the Save buttons sit at the bottom of the tickets, level across a row" do
    page.driver.browser.manage.window.resize_to(1440, 1000)
    sign_in_as(@user)
    visit my_events_path(view: "grid")
    # A submitted deck is folded behind its + (2026-12-10): open it to see its Save.
    find("[data-upcoming-event='#{@with_deck.slug}'] [data-my-deck-summary]").click

    gaps =
      [@with_deck, @without].map do |event|
        page.evaluate_script(<<~JS)
          (() => { const t = document.querySelector("[data-upcoming-event='#{event.slug}']");
                   const save = t.querySelector("[data-my-decklist-form] button[type=submit]").getBoundingClientRect();
                   const stub = t.querySelector(".lp-evr-stub").getBoundingClientRect();
                   return [Math.round(save.bottom), Math.round(stub.top - save.bottom)]; })()
        JS
      end
    assert_equal 1, gaps.map(&:first).uniq.size, "both Save buttons on one line: #{gaps.inspect}"
    assert(gaps.all? { |(_, gap)| gap.between?(0, 24) }, "each Save right above the foot: #{gaps.inspect}")
  end
end
