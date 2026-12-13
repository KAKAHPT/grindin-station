# frozen_string_literal: true

require "application_system_test_case"

# Organizer pop-ups left the old near-black (owner, 2026-12-05: a light grey body, light fields); since 2026-12-13 they
# wear the event forms' glass: the card glass, the body without its own ground, the fields dark glass.
class OrganizerDialogsColoursTest < ApplicationSystemTestCase
  def background(selector)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).backgroundColor")
  end

  test "the result dialog is glass" do
    tournament = events(:small_tournament_swiss)
    round = tournament.rounds.swiss_rounds.first
    pod = round.pods.first
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_round_path(tournament, round)
    within("#pod_#{pod.id}") { click_link "Insert result" }
    assert_selector "[data-modal-body]"

    assert_equal "rgba(30, 34, 39, 0.82)", background("[data-modal-card]")
    assert_equal "rgba(0, 0, 0, 0)", background("[data-modal-body]")
  end

  # Owner, 2026-12-07: a form opened as a whole page (modal_page) kept the near-black body. New circuit, the case
  # then, wears the event forms' glass since 2026-12-13 (circuit_form_look_test); Add player opened by its address
  # is such a page too.
  test "a form opened as a whole page (Add player) is the same glass" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as(users(:organizer_user))
    visit new_organizer_tournament_event_participant_path(tournament)
    assert_selector "[data-modal-body]"

    assert_equal "rgba(30, 34, 39, 0.82)", background("[data-modal-card]")
    assert_equal "rgba(0, 0, 0, 0)", background("[data-modal-body]")
  end

  test "Add call in the Judge Center uses the dark glass fields" do
    tournament = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(tournament)
    find("[data-judge-add-call] summary").click

    field = "getComputedStyle(document.querySelector('[data-judge-add-call] select')).backgroundColor"
    assert_equal "rgba(255, 255, 255, 0.06)", page.evaluate_script(field)
  end
end
