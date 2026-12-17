# frozen_string_literal: true

require "test_helper"

# A circuit ending in a final on the public side (owner, 2026-12-17): the card's strip (the final once the circuit's
# events are over, then its winner as champion) and the circuit page's Final line with the tournament, Top X and,
# once played, the champion. A circuit ending by its standings has none.
class CircuitFinalPublicTest < ActionDispatch::IntegrationTest
  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = circuits(:standard_circuit)
    @circuit.update!(event_organizer: @organizer)
    @card = "a.circuit-card[data-circuit='#{@circuit.id}']"
    @final = Tournament.create!(name: "The Final", event_organizer: @organizer, state: :registration_open,
                                start_time: 40.days.from_now, end_time: 40.days.from_now + 8.hours)
  end

  test "a circuit ending by its standings has no Final line" do
    get circuit_path(@circuit)

    assert_response :success
    assert_select "[data-circuit-final]", 0
  end

  test "the Final line names the tournament and the top, then the champion once played" do
    @circuit.update!(ending: "final", final_event: @final, final_spots: 16)

    get circuit_path(@circuit)
    assert_select "[data-circuit-final]" do
      assert_select "a[href='#{play_event_path(@final.slug)}']", text: "The Final"
      assert_select "*", text: /Top 16/
    end
    assert_select "[data-circuit-champion]", 0

    winner = EventParticipant.create!(event: @final, player: players(:player_one), accepted_terms: true)
    winner.update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
    @final.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
    get circuit_path(@circuit)
    assert_select "[data-circuit-final] [data-circuit-champion]", text: /#{players(:player_one).name}/
  end

  test "a draft final is not shown" do
    @circuit.update!(ending: "final", final_event: @final, final_spots: 16)
    @final.update_columns(state: Tournament.states.fetch("draft")) # rubocop:disable Rails/SkipsModelValidations

    get circuit_path(@circuit)
    assert_select "[data-circuit-final]", 0
  end

  test "the organizer's Final section names the champion once played" do
    @circuit.update!(ending: "final", final_event: @final, final_spots: 16)
    winner = EventParticipant.create!(event: @final, player: players(:player_one), accepted_terms: true)
    winner.update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
    @final.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }

    get organizer_circuit_path(@circuit)
    assert_select "[data-circuit-final-section] [data-final-head] [data-final-champion]",
                  text: /#{players(:player_one).name}/
  end

  test "with a final: over and the final still to play shows the final, then its winner as champion" do
    stage(start_time: 9.days.ago, state: :finished)
    @circuit.circuit_standings.create!(player: players(:player_two), points: 410, best_result: 200, events_count: 1,
                                       events_counted: 1, tiebreak: [1])
    day = Time.zone.local(Time.zone.today.year + 1, 2, 7, 10)
    final = Tournament.create!(name: "Card Final", event_organizer: @organizer, state: :registration_open,
                               address: "Avenida 1, Porto", start_time: day, end_time: day + 8.hours)
    @circuit.update!(ending: "final", final_event: final, final_spots: 8)

    get circuits_path
    assert_select "#{@card} [data-circuit-final]" do
      assert_select "span", text: "Final"
      assert_select "i", text: "Porto · 7 Feb"
    end
    assert_select "#{@card} [data-circuit-leader]", count: 0

    winner = EventParticipant.create!(event: final, player: players(:player_three), accepted_terms: true)
    winner.update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
    final.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
    get circuits_path
    assert_select "#{@card} [data-circuit-champion]" do
      assert_select "span", text: "Champion"
      assert_select "i", text: players(:player_three).name
    end
    assert_select "#{@card} [data-circuit-final]", count: 0
  end

  test "with a final, a running circuit still shows its leader, never champion before the final" do
    stage(start_time: 4.days.ago, state: :finished)
    @circuit.circuit_standings.create!(player: players(:player_two), points: 410, best_result: 200, events_count: 1,
                                       events_counted: 1, tiebreak: [1])
    final = Tournament.create!(name: "Card Final", event_organizer: @organizer, state: :draft,
                               start_time: 60.days.from_now, end_time: 60.days.from_now + 8.hours)
    @circuit.update!(ending: "final", final_event: final, final_spots: 8)
    get circuits_path
    assert_select "#{@card} [data-circuit-leader] span", text: "Leader"

    @circuit.events.where("start_time > ?", Time.current).destroy_all
    get circuits_path
    assert_select "#{@card} [data-circuit-state=over]"
    assert_select "#{@card} [data-circuit-leader] span", text: "Leader"
    assert_select "#{@card} [data-circuit-final]", count: 0
  end

  def stage(start_time:, state: :registration_open)
    Tournament.create!(name: "Stage #{SecureRandom.hex(3)}", event_organizer: @organizer, circuit: @circuit,
                       state: state, start_time: start_time, end_time: start_time + 8.hours)
  end
end
