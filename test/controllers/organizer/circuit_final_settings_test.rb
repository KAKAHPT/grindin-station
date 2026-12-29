# frozen_string_literal: true

require "test_helper"

module Organizer
  # The circuit's settings: how it ends (2026-12-17). A final links one of the organizer's tournaments and
  # turns its Invitation only on; going back to the standings unlinks it and leaves the tournament as it is.
  class CircuitFinalSettingsTest < ActionDispatch::IntegrationTest
    setup do
      @circuit = circuits(:standard_circuit)
      @final = Tournament.create!(name: "The Final", event_organizer: event_organizers(:standard_organizer),
                                  state: :registration_open, start_time: 30.days.from_now,
                                  end_time: 30.days.from_now + 8.hours)
      post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                              password: "password123" } }
    end

    def save(**fields)
      patch organizer_circuit_path(@circuit), params: { circuit: { name: @circuit.name, **fields } }
    end

    test "a refused circuit comes back with the button that sends it again" do
      wrong = { ending: "final", final_spots: "40", final_event_id: "" }
      post organizer_circuits_path, params: { circuit: { name: "New circuit", **wrong } }
      assert_response :unprocessable_entity
      assert_select "[data-form-footer] [type=submit]"

      save(**wrong)
      assert_response :unprocessable_entity
      assert_select "[data-form-footer] [type=submit]"
    end

    test "the form asks how the circuit ends, the final's fields under the second choice" do
      get edit_organizer_circuit_path(@circuit)

      assert_response :success
      assert_select "fieldset[data-circuit-ending] input[type=radio][name='circuit[ending]'][value=standings][checked]"
      assert_select "fieldset[data-circuit-ending] input[type=radio][name='circuit[ending]'][value=final]"
      assert_select "[data-circuit-final-fields] input[name='circuit[final_spots]'][min='1'][max='512']"
      assert_select "[data-circuit-final-fields] select[name='circuit[final_event_id]'] option[value='#{@final.id}']"
    end

    test "a final is saved, its tournament turned to invitation only, and the change audited" do
      assert_difference -> { AuditEvent.where(action: "circuit_final_set").count }, 1 do
        save(ending: "final", final_spots: "40", final_event_id: @final.id)
      end

      assert_redirected_to organizer_circuit_path(@circuit, tab: "settings")
      @circuit.reload
      assert_predicate @circuit, :final?
      assert_equal 40, @circuit.final_spots
      assert_equal @final, @circuit.final_event
      assert @final.reload.invitation_only
    end

    test "a final without its tournament is refused in the form" do
      save(ending: "final", final_spots: "40", final_event_id: "")

      assert_response :unprocessable_entity
      assert_not @circuit.reload.final?
    end

    test "back to the standings: the link and the places go, the tournament keeps its setting" do
      @circuit.update!(ending: "final", final_event: @final, final_spots: 40)
      @final.update!(invitation_only: true)

      save(ending: "standings", final_spots: "40", final_event_id: @final.id)

      @circuit.reload
      assert_not @circuit.final?
      assert_nil @circuit.final_event_id
      assert_nil @circuit.final_spots
      assert @final.reload.invitation_only
    end

    test "a form sent without the ending keeps the circuit as it was" do
      save(description: "Spring season")

      assert_equal "standings", @circuit.reload.ending
      assert_equal "Spring season", @circuit.description
    end
  end
end
