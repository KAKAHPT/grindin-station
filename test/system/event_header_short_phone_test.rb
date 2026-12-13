# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-13: on a phone the banner inside a tournament's and a league's pages took too much room. Half the
# height: the picture lies behind the text (not above it), the name, the line with the players, share and bookmark at
# the side, and no Grindin mark in its corner. Computers keep theirs.
class EventHeaderShortPhoneTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
  end

  test "on a phone the tournament's banner is short, the picture behind the text" do
    use_phone_viewport(width: 390, height: 844)
    visit play_event_path(@tournament.slug)

    head = box("[data-event-header]")
    assert_operator head["height"], :<=, 130, "the banner is about half its old height (220 px)"
    picture = box("[data-event-header] .evhead-bg")
    assert_in_delta head["height"], picture["height"], 1, "the picture lies behind the whole banner"
    title = box("[data-event-header] .evhead-title")
    assert_operator title["top"], :<, head["top"] + 50, "the name starts near the top, not under the picture"
    assert_no_selector "[data-event-header] .evhead-corner", visible: :visible # no Grindin mark in the corner
    share = box("[data-event-header] > .share-btn")
    assert_operator share["bottom"], :<=, head["bottom"], "share stays inside the banner"
  end

  test "on a phone the league's banner is short too" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                 state: :registration_open)
    use_phone_viewport(width: 390, height: 844)
    visit league_path(league)

    assert_operator box("[data-event-header]")["height"], :<=, 130
  end

  test "on a computer the banner stays as it was" do
    page.driver.browser.manage.window.resize_to(1280, 900)
    visit play_event_path(@tournament.slug)

    assert_operator box("[data-event-header]")["height"], :>=, 140, "the computer keeps its minimum height"
    assert_selector "[data-event-header] .evhead-corner", visible: :visible
    width = "getComputedStyle(document.querySelector('[data-event-header] .evhead-bg')).width"
    assert_equal "330px", page.evaluate_script(width)
  end

  private

  def box(selector)
    page.evaluate_script(<<~JS)
      (() => { const r = document.querySelector(#{selector.to_json}).getBoundingClientRect();
               return { top: r.top, bottom: r.bottom, height: r.height }; })()
    JS
  end
end
