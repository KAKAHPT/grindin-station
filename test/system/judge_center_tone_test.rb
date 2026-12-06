# frozen_string_literal: true

require "application_system_test_case"

# The Judge Center in the lighter tone of the public pairings (owner, 2026-12-05): each table is a pairing pod's grey
# card under the same dark band, its seats striped light, and the search is the pairings' light field.
class JudgeCenterToneTest < ApplicationSystemTestCase
  test "the tables and the search are as light as the pairings" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)

    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(tournament)
    assert_selector "[data-judge-table]", count: 2

    assert_equal "rgb(70, 75, 81)", style("[data-judge-table]", "backgroundColor")
    assert_equal "rgba(255, 255, 255, 0.18)", style("[data-judge-table]", "borderTopColor")
    assert_equal "rgb(38, 43, 49)", style("[data-judge-table-head]", "backgroundColor")
    assert_equal "rgba(255, 255, 255, 0.08)", style("[data-judge-seats] > li:nth-child(odd)", "backgroundColor")
    assert_equal "rgb(233, 236, 239)", style("label:has(> [data-judge-search])", "backgroundColor")
    assert_equal "rgb(20, 23, 26)", style("[data-judge-search]", "color")
  end

  private

  def style(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
