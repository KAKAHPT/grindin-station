# frozen_string_literal: true

require "application_system_test_case"

# The Judge Center's tables wear the public pairings' look (owner, 2026-12-05; new look 2026-12-12): the pods'
# graphite card, a thin line under the head, no stripes; the search is the organizer fields' dark glass (2026-12-13).
class JudgeCenterToneTest < ApplicationSystemTestCase
  test "the tables and the search are as light as the pairings" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)

    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(tournament)
    assert_selector "[data-judge-table]", count: 2

    assert_equal "rgba(30, 34, 39, 0.82)", style("[data-judge-table]", "backgroundColor")
    assert_equal "rgba(255, 255, 255, 0.16)", style("[data-judge-table-head]", "borderBottomColor")
    assert_equal "rgba(0, 0, 0, 0)", style("[data-judge-seats] > li:nth-child(odd)", "backgroundColor")
    assert_equal "rgba(255, 255, 255, 0.06)", style("label:has(> [data-judge-search])", "backgroundColor")
    assert_equal "rgb(255, 255, 255)", style("[data-judge-search]", "color")
  end

  private

  def style(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
