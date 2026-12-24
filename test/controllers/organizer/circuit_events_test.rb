# frozen_string_literal: true

require "test_helper"

module Organizer
  # The circuit page's own events: "Add existing event" (the organizer's events not in the circuit, each with Add),
  # the list with Remove from circuit, and the requests card, always shown.
  class CircuitEventsTest < ActionDispatch::IntegrationTest
    setup do
      @circuit = circuits(:standard_circuit)
      @event = events(:standard_tournament)
      post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                              password: "password123" } }
    end

    test "the list offers the organizer's events not in the circuit, and Add puts one in" do
      get organizer_circuit_path(@circuit)
      assert_select "[data-circuit-add-existing] [data-addable-event='#{@event.id}'] form[action=?]",
                    organizer_circuit_events_path(@circuit)

      post organizer_circuit_events_path(@circuit), params: { event_id: @event.id }

      assert_redirected_to organizer_circuit_path(@circuit)
      assert_equal @circuit, @event.reload.circuit
      get organizer_circuit_path(@circuit)
      assert_select "[data-addable-event='#{@event.id}']", 0
    end

    test "an event in another circuit of the organizer moves here" do
      other = Circuit.create!(name: "Regional", event_organizer: @circuit.event_organizer)
      @event.update!(circuit: other)

      get organizer_circuit_path(@circuit)
      assert_select "[data-addable-event='#{@event.id}']", text: /now in Regional/

      post organizer_circuit_events_path(@circuit), params: { event_id: @event.id }
      assert_equal @circuit, @event.reload.circuit
    end

    # A league's name linked to /t/<slug>, which answers 404 (full check, 2026-12-15).
    test "another organizer's league in the circuit links to the league's page" do
      other = User.create!(name: "Guest Org", email_address: "guest-#{SecureRandom.hex(3)}@example.com",
                           password: "password123")
      league = League.create!(name: "Circuit League", event_organizer: EventOrganizer.create!(user: other),
                              state: :registration_open, start_time: 1.day.from_now, end_time: 20.days.from_now)
      league.update_columns(circuit_id: @circuit.id) # rubocop:disable Rails/SkipsModelValidations -- joined by request

      get organizer_circuit_path(@circuit)

      assert_select "[data-circuit-guest-event='#{league.id}'] a[href=?]", league_path(league.slug),
                    text: "Circuit League"
      assert_select "a[href=?]", play_event_path(league.slug), count: 0
    end

    test "the circuit's events are one list with Edit and Remove from circuit, which takes the event out" do
      @event.update!(circuit: @circuit)

      get organizer_circuit_path(@circuit)
      row = "[data-circuit-events-list] [data-circuit-event='#{@event.id}']"
      assert_select "#{row} a[href=?]", organizer_tournament_path(@event), text: @event.name
      assert_select "#{row} form[action=?] input[name=_method][value=delete]",
                    organizer_circuit_event_path(@circuit, @event)

      delete organizer_circuit_event_path(@circuit, @event)

      assert_redirected_to organizer_circuit_path(@circuit)
      assert_nil @event.reload.circuit
    end

    test "another organizer's event cannot be added this way" do
      owner = User.create!(name: "Someone Else", email_address: "else-add@example.com", password: "password123")
      owner.initialize_organizer
      @event.update_columns(event_organizer_id: owner.event_organizer.id) # rubocop:disable Rails/SkipsModelValidations

      post organizer_circuit_events_path(@circuit), params: { event_id: @event.id }

      assert_response :not_found
      assert_nil @event.reload.circuit
    end

    test "the requests card always shows: closed, with the way to open it" do
      get organizer_circuit_path(@circuit)

      assert_select "#circuit-requests h2 + p", 0 # nobody can ask, so nothing says they can (owner, 2026-12-24)
      assert_select "[data-circuit-requests] [data-circuit-requests-closed] a[href=?]",
                    edit_organizer_circuit_path(@circuit)
    end
  end
end
