# frozen_string_literal: true

require "application_system_test_case"

# Organizer pop-ups on the new greys (owner, 2026-12-05): the result dialog's body is a light grey, not the old
# near-black, and the Judge Center's Add call fields are the organizer's light fields.
class OrganizerDialogsColoursTest < ApplicationSystemTestCase
  def rgb_sum(selector)
    colour = page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).backgroundColor")
    colour[/rgba?\(([^)]*)\)/, 1].split(",").first(3).sum(&:to_i)
  end

  test "the result dialog has a light grey body" do
    tournament = events(:small_tournament_swiss)
    round = tournament.rounds.swiss_rounds.first
    pod = round.pods.first
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_round_path(tournament, round)
    within("#pod_#{pod.id}") { click_link "Insert result" }
    assert_selector "[data-modal-body]"

    assert_operator rgb_sum("[data-modal-body]"), :>=, 180, "the dialog body is still near-black"
  end

  # Owner, 2026-12-07: a form opened as a whole page (modal_page) kept the near-black body. New circuit, the case
  # then, wears the event forms' glass since 2026-12-13 (circuit_form_look_test); Add player opened by its address
  # is such a page too.
  test "a form opened as a whole page (Add player) has the same light grey body" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as(users(:organizer_user))
    visit new_organizer_tournament_event_participant_path(tournament)
    assert_selector "[data-modal-body]"

    assert_operator rgb_sum("[data-modal-body]"), :>=, 180, "the page form's body is still near-black"
  end

  test "Add call in the Judge Center uses the light organizer fields" do
    tournament = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(tournament)
    find("[data-judge-add-call] summary").click

    field = "getComputedStyle(document.querySelector('[data-judge-add-call] select')).backgroundColor"
    assert_equal "rgb(238, 240, 242)", page.evaluate_script(field)
  end
end
