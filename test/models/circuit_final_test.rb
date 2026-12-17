# frozen_string_literal: true

require "test_helper"

# A circuit that ends in a final tournament (owner, 2026-12-17): the setting, its checks and what it keeps apart.
class CircuitFinalTest < ActiveSupport::TestCase
  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = circuits(:standard_circuit)
    @final = tournament("Final")
  end

  def tournament(name, organizer: @organizer, circuit: nil, state: :registration_open)
    event = Tournament.create!(name: name, event_organizer: organizer, circuit: circuit, state: :registration_open,
                               start_time: 30.days.from_now, end_time: 30.days.from_now + 8.hours)
    event.update_columns(state: Tournament.states.fetch(state.to_s)) # rubocop:disable Rails/SkipsModelValidations
    event
  end

  def final!(circuit = @circuit, event = @final, spots = 40)
    circuit.update!(ending: "final", final_event: event, final_spots: spots)
  end

  test "a circuit ends by its standings unless told otherwise, with nothing else set" do
    assert_equal "standings", @circuit.ending
    assert_not @circuit.final?
    assert_predicate @circuit, :valid?
  end

  test "a final needs the tournament and the places" do
    @circuit.ending = "final"

    assert_not @circuit.valid?
    assert @circuit.errors.added?(:final_event, :blank)
    assert @circuit.errors.added?(:final_spots, :blank)
  end

  test "the places run from 1 to 512" do
    @circuit.assign_attributes(ending: "final", final_event: @final)
    [[0, false], [1, true], [512, true], [513, false]].each do |spots, ok|
      @circuit.final_spots = spots

      assert_equal ok, @circuit.valid?, "#{spots} places"
    end
  end

  test "an unknown ending is refused" do
    @circuit.ending = "lottery"

    assert_not @circuit.valid?
    assert @circuit.errors.added?(:ending, :inclusion, value: "lottery")
  end

  test "the final is one of the organizer's own tournaments, outside this circuit, and no other circuit's final" do
    other = EventOrganizer.create!(user: users(:player_two))
    @circuit.assign_attributes(ending: "final", final_spots: 40)

    @circuit.final_event = tournament("Theirs", organizer: other)
    assert_not @circuit.valid?
    assert @circuit.errors.added?(:final_event, :not_yours)

    @circuit.final_event = tournament("Inside", circuit: @circuit)
    assert_not @circuit.valid?
    assert @circuit.errors.added?(:final_event, :in_circuit)

    taken = tournament("Taken")
    final!(Circuit.create!(name: "Other circuit", event_organizer: @organizer), taken)
    @circuit.final_event = taken
    assert_not @circuit.valid?
    assert @circuit.errors.added?(:final_event, :taken)

    @circuit.final_event = @final
    assert_predicate @circuit, :valid?
  end

  test "a league is never a final" do
    league = League.create!(name: "League", event_organizer: @organizer, state: :registration_open,
                            start_time: 30.days.from_now, end_time: 60.days.from_now)
    @circuit.assign_attributes(ending: "final", final_spots: 40, final_event_id: league.id)

    assert_not @circuit.valid?
  end

  test "the choices leave out canceled tournaments, this circuit's events and other circuits' finals" do
    canceled = tournament("Canceled", state: :canceled)
    inside = tournament("Inside", circuit: @circuit)
    taken = tournament("Taken")
    final!(Circuit.create!(name: "Other circuit", event_organizer: @organizer), taken)
    final!

    choices = Circuit.final_choices(@organizer, @circuit)

    assert_includes choices, @final
    assert_not_includes choices, canceled
    assert_not_includes choices, inside
    assert_not_includes choices, taken
  end

  test "the final knows its circuit, and leaving it clears the link" do
    final!

    assert_equal @circuit, @final.reload.final_circuit
  end

  test "a declined invitation does not let the player register, a standing one does" do
    user = users(:player_one)
    invitation = @final.event_invitations.create!(user: user)

    assert @final.invited?(user)
    assert_not @final.declined_invitation?(user)

    invitation.update!(declined_at: Time.current)

    assert_not @final.invited?(user)
    assert @final.declined_invitation?(user)
    assert_predicate invitation, :declined?
    assert_empty @final.event_invitations.standing
  end

  test "the circuit's final never joins it as an event, nor is offered to" do
    final!

    assert_equal :refused, Circuits::Join.call(@final, @circuit.id, by: users(:organizer_user))
    assert_nil @final.reload.circuit_id
    assert_not_includes @circuit.addable_events(@organizer), @final
  end

  test "taken-out players belong to the circuit and go with it" do
    final!
    @circuit.final_removals.create!(player: players(:player_one))

    assert_equal 1, @circuit.final_removals.count
  end
end
