# frozen_string_literal: true

require "test_helper"

module Organizer
  # Owner, 2026-12-11: the organizer sets when the circuit starts and ends; its cards read the season from those
  # dates (the year, or "2026/27" across two years), and from the latest event's year only without them.
  class CircuitSeasonTest < ActionDispatch::IntegrationTest
    setup do
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
      @circuit = Circuit.create!(name: "Liga Norte", event_organizer: event_organizers(:standard_organizer))
    end

    test "the form has both dates; saved, the circuit card shows the season" do
      get edit_organizer_circuit_path(@circuit)
      assert_select "input[type=date][name='circuit[starts_on]']"
      assert_select "input[type=date][name='circuit[ends_on]']"

      get circuits_path
      assert_select "a[data-circuit='#{@circuit.id}'] [data-card-season] b", text: "–"

      patch organizer_circuit_path(@circuit), params: { circuit: { starts_on: "2027-01-10", ends_on: "2027-11-30" } }
      assert_redirected_to organizer_circuit_path(@circuit)
      get circuits_path
      assert_select "a[data-circuit='#{@circuit.id}'] [data-card-season] b", text: "2027"

      get circuit_path(@circuit)
      assert_select "[data-circuit-period]", text: /10 Jan 2027.*30 Nov 2027/m
    end

    test "a circuit across two years reads 2026/27; one date alone gives its year" do
      @circuit.update!(starts_on: Date.new(2026, 9, 1), ends_on: Date.new(2027, 6, 30))
      assert_equal "2026/27", @circuit.season

      @circuit.update!(ends_on: nil)
      assert_equal "2026", @circuit.season
      @circuit.update!(starts_on: nil)
      assert_nil @circuit.season
    end

    test "an end before the start is refused" do
      patch organizer_circuit_path(@circuit), params: { circuit: { starts_on: "2027-05-01", ends_on: "2027-04-01" } }

      assert_response :unprocessable_entity
      assert_nil @circuit.reload.starts_on
    end

    test "the set dates win over the events' year; clearing them goes back to it" do
      day = Time.zone.local(2025, 3, 1)
      Tournament.create!(name: "Stage 1", event_organizer: event_organizers(:standard_organizer), circuit: @circuit,
                         state: :finished, start_time: day, end_time: day)
      @circuit.update!(starts_on: Date.new(2027, 1, 1), ends_on: Date.new(2027, 12, 31))
      get circuits_path
      assert_select "a[data-circuit='#{@circuit.id}'] [data-card-season] b", text: "2027"

      patch organizer_circuit_path(@circuit), params: { circuit: { starts_on: "", ends_on: "" } }
      get circuits_path
      assert_select "a[data-circuit='#{@circuit.id}'] [data-card-season] b", text: "2025"
    end
  end
end
