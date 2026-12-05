# frozen_string_literal: true

require "application_system_test_case"

# The Judge Center's search above the round's tables (owner, 2026-12-05): a player's name or a table number
# leaves only the matching tables.
class JudgeCenterSearchTest < ApplicationSystemTestCase
  test "a name or a table number filters the tables" do
    tournament = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)
    first, second, third = round.pods.order(:number).to_a
    second.seatings.order(:order).last.event_participant.player.update!(user: nil, guest_name: "Zebedeu Tavares")

    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(tournament)
    assert_selector "[data-judge-table]", count: 3

    find("[data-judge-search]").fill_in with: "ZEBEDEU"
    assert_selector "[data-judge-table]", count: 1
    assert_selector "[data-judge-table='#{second.number}']"

    find("[data-judge-search]").fill_in with: third.number.to_s
    assert_selector "[data-judge-table]", count: 1
    assert_selector "[data-judge-table='#{third.number}']"

    find("[data-judge-search]").fill_in with: ""
    assert_selector "[data-judge-table]", count: 3
    assert_selector "[data-judge-table='#{first.number}']"
  end
end
