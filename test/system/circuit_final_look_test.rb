# frozen_string_literal: true

require "application_system_test_case"

# The circuit final (2026-12-17) on computers and phones: the organizer's Final section never scrolls sideways,
# every seat's name shows and its buttons stay inside the screen; the circuit form shows the final's fields only with
# A final event chosen; the player's I can't go sits with Register without spilling out of a phone's screen.
class CircuitFinalLookTest < ApplicationSystemTestCase
  WIDTHS = [[1280, 900], [390, 844], [360, 780]].freeze

  # Sideways scroll, names that show no letters or run out of the screen, buttons past the screen's right edge.
  FINAL_LOOK = <<~JS
    (() => {
      const width = document.documentElement.clientWidth;
      const section = document.querySelector("[data-circuit-final-section]");
      const out = (el) => { const r = el.getBoundingClientRect(); return r.width < 1 || r.left < 0 || r.right > width + 0.5; };
      return {
        scrolls: document.documentElement.scrollWidth > width,
        rows: section.querySelectorAll("li.cf-row").length,
        hiddenNames: [...section.querySelectorAll(".cf-name")].filter(out).map((el) => el.textContent.trim()),
        buttonsOut: [...section.querySelectorAll(".cf-act button, [data-final-invite]")].filter(out).length
      };
    })()
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = circuits(:standard_circuit)
    @circuit.update!(event_organizer: @organizer)
    @final = Tournament.create!(name: "The Final of the Northern Circuit", event_organizer: @organizer,
                                state: :registration_open, start_time: 30.days.from_now,
                                end_time: 30.days.from_now + 8.hours)
    @circuit.update!(ending: "final", final_event: @final, final_spots: 4)
    played = Tournament.create!(name: "Played", event_organizer: @organizer, circuit: @circuit,
                                state: :registration_open, start_time: 10.days.ago, end_time: 10.days.ago + 8.hours)
    played.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
  end

  test "the Final section fits at 1280, 390 and 360 px with every name and button in sight" do
    seat_the_standings
    sign_in_as(users(:organizer_user))

    WIDTHS.each do |width, height|
      if width == 1280
        page.driver.browser.manage.window.resize_to(width, height)
      else
        use_phone_viewport(width: width, height: height)
      end
      visit organizer_circuit_path(@circuit, tab: "final", anchor: "circuit-final")
      assert_selector "[data-circuit-final-section] [data-final-seat]", count: 4
      assert_selector "[data-circuit-final-section] .cf-name", text: /Bartholomew Montgomery/

      look = page.evaluate_script(FINAL_LOOK)
      assert_equal({ "scrolls" => false, "rows" => 6, "hiddenNames" => [], "buttonsOut" => 0 }, look, "at #{width} px")
    end
  end

  test "the circuit form shows the final's fields only with A final event chosen" do
    @circuit.update!(ending: "standings", final_event: nil, final_spots: nil)
    sign_in_as(users(:organizer_user))
    use_phone_viewport(width: 390, height: 844)
    visit edit_organizer_circuit_path(@circuit)

    assert_no_selector "[data-circuit-final-fields]", visible: :visible
    find("input[name='circuit[ending]'][value='final']", visible: :all).click
    assert_selector "[data-circuit-final-fields] select[name='circuit[final_event_id]']", visible: :visible
    assert_equal false, page.evaluate_script("document.documentElement.scrollWidth > innerWidth")
  end

  test "I can't go stays inside a phone's screen beside Register" do
    tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    tournament.update!(invitation_only: true)
    user = users(:player_five)
    tournament.event_invitations.create!(user: user, invited_by: users(:organizer_user))
    sign_in_as(user)

    [[390, 844], [360, 780]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit play_event_path(tournament.slug)
      button = find("[data-registration] button[data-invitation-decline]")
      box = page.evaluate_script("(() => { const r = arguments[0].getBoundingClientRect(); " \
                                 "return [r.left, r.right, innerWidth, document.documentElement.scrollWidth]; })()",
                                 button)
      assert_operator box[0], :>=, 0, "at #{width} px"
      assert_operator box[1], :<=, box[2], "at #{width} px"
      assert_operator box[3], :<=, box[2], "the page scrolls sideways at #{width} px"
    end
  end

  private

  # Four seats (one registered, one invited, one who declined, one still to invite), one taken out and one below.
  def seat_the_standings
    users(:player_one).update_columns(name: "Bartholomew Montgomery-Fitzgerald the Third") # rubocop:disable Rails/SkipsModelValidations
    keys = %i[player_one player_two player_three player_four player_five player_six]
    keys.each_with_index do |key, index|
      CircuitStanding.create!(circuit: @circuit, player: players(key), points: 900 - (index * 100))
    end
    answer_the_seats
  end

  def answer_the_seats
    EventParticipant.create!(event: @final, player: players(:player_one), accepted_terms: true)
    @final.event_invitations.create!(user: users(:player_two), invited_by: users(:organizer_user))
    @final.event_invitations.create!(user: users(:player_three), invited_by: users(:organizer_user),
                                     declined_at: Time.current)
    CircuitFinalRemoval.create!(circuit: @circuit, player: players(:player_four), removed_by: users(:organizer_user))
  end
end
