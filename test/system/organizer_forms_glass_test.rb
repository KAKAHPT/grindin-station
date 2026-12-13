# frozen_string_literal: true

require "application_system_test_case"

# Every organizer form in the new look (owner on a phone, 2026-12-13): the pop-ups and the forms opened as a page
# wear the event forms' glass card, and every field on an organizer page (staff, invitations, the round page's search,
# the Judge Center, the circuit's points) is dark glass with white letters instead of the old almost white field.
# The admin area keeps its own fields.
class OrganizerFormsGlassTest < ApplicationSystemTestCase
  GLASS_CARD = "rgba(30, 34, 39, 0.82)"
  GLASS_FIELD = "rgba(255, 255, 255, 0.06)"
  WHITE = "rgb(255, 255, 255)"

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    CreatePodsJob.perform_now(@round.id) if @round.pods.none?
    @pod = @round.pods.first
    @entry = @tournament.event_participants.first
    sign_in_as(users(:organizer_user))
    use_phone_viewport(width: 390, height: 844)
  end

  def look(field)
    page.evaluate_script(<<~JS)
      (() => {
        const bg = (el) => el && getComputedStyle(el).backgroundColor;
        const f = document.querySelector(#{field.to_json});
        return { card: bg(document.querySelector("[data-modal-card]")),
                 body: bg(document.querySelector("[data-modal-body]")),
                 field: bg(f), text: f && getComputedStyle(f).color };
      })()
    JS
  end

  def assert_glass_form(path, field)
    visit path
    assert_selector "[data-modal-card]"
    seen = look(field)
    assert_equal GLASS_CARD, seen["card"], "card on #{path}"
    assert_equal "rgba(0, 0, 0, 0)", seen["body"], "body on #{path}"
    assert_equal GLASS_FIELD, seen["field"], "field on #{path}"
    assert_equal WHITE, seen["text"], "letters on #{path}"
  end

  test "the pop-up forms opened as a page are glass" do
    assert_glass_form new_organizer_tournament_event_participant_path(@tournament),
                      "input[type=email], input.field-input"
    assert_glass_form new_organizer_tournament_infraction_path(@tournament, player_id: @entry.player_id),
                      "select.field-input"
    assert_glass_form new_organizer_tournament_round_pod_result_path(@tournament, @round, @pod), "select.field-input"
    assert_glass_form new_organizer_tournament_deck_check_path(@tournament, participant_id: @entry.id), "textarea"
    assert_glass_form organizer_tournament_judge_sheet_path(@tournament, @entry, tab: "notes", write: 1), "textarea"
  end

  test "the fields on organizer pages are dark glass" do
    visit organizer_tournament_staff_index_path(@tournament)
    assert_equal GLASS_FIELD, look("form[action$='/staff'] .field-input")["field"]

    visit organizer_tournament_invitations_path(@tournament)
    search = "form[action$='/invitations'] input[type=search], form[action$='/invitations'] .field-input"
    assert_equal GLASS_FIELD, look(search)["field"]

    visit organizer_tournament_round_path(@tournament, @round)
    seen = look("#table-search")
    assert_equal GLASS_FIELD, seen["field"]
    assert_equal WHITE, seen["text"]

    circuit = Circuit.create!(name: "Liga Norte", event_organizer: users(:organizer_user).event_organizer)
    visit organizer_circuit_path(circuit)
    assert_equal GLASS_FIELD, look(".co-num")["field"]
  end
end
