# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-10: in /my-events' Upcoming grid, opening one ticket's decklist (the +) made the tickets beside it
# grow too and the row lost its shape. Only the opened ticket grows; the others keep their size.
class MyEventsOpenDeckAloneTest < ApplicationSystemTestCase
  teardown do
    ENV["MOXFIELD_USER_AGENT"] = @previous_agent
    page.driver.browser.manage.window.resize_to(1280, 960) # back to the size the other tests expect
  end

  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @user = users(:player_one)
    @slugs =
      Array.new(3) do
        event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                        state: :registration_open)
        entry = event.event_participants.first
        entry.update!(player: @user.player)
        entry.update_columns(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg", # rubocop:disable Rails/SkipsModelValidations
                             deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 1.day.ago)
        event.slug
      end
  end

  def heights
    evaluate_script(<<~JS)
      #{@slugs.to_json}.map((slug) => document.querySelector(`[data-upcoming-event='${slug}']`).getBoundingClientRect().height)
    JS
  end

  test "opening one ticket's decklist leaves the tickets beside it as they were" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    sign_in_as(@user)
    visit my_events_path(view: "grid")
    before = heights

    find("[data-upcoming-event='#{@slugs.first}'] [data-my-deck-summary]").click
    assert_selector "[data-upcoming-event='#{@slugs.first}'] [data-my-decklist-form]", visible: :visible
    after = heights

    assert_operator after.first, :>, before.first + 40, "the opened ticket grows"
    assert_in_delta before[1], after[1], 1, "the next ticket keeps its size"
    assert_in_delta before[2], after[2], 1, "the third ticket keeps its size"

    find("[data-upcoming-event='#{@slugs.first}'] [data-my-deck-summary]").click
    assert_no_selector "[data-upcoming-event='#{@slugs.first}'] [data-my-decklist-form]", visible: :visible
    assert_equal before.map(&:round), heights.map(&:round), "closed again, the row is as before"
  end
end
