# frozen_string_literal: true

require "test_helper"

module Organizer
  # A request to join another organizer's circuit outlives the settings form. Seen on staging (2026-12-28): the Circuit
  # field came back blank, so saving any other setting withdrew the request in silence.
  class CircuitRequestKeptTest < ActionDispatch::IntegrationTest
    setup do
      owner = User.create!(name: "Circuit Owner", email_address: "owner-kept@example.com", password: "password123")
      owner.initialize_organizer
      @circuit = Circuit.create!(name: "National", event_organizer: owner.event_organizer, accepts_requests: true)
      @event = events(:small_tournament)
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    end

    test "saving the settings as the page sends them keeps the request, and choosing none withdraws it" do
      request = ask

      assert_equal @circuit.id, chosen_circuit
      patch organizer_tournament_path(@event), params: { tournament: { name: "Renamed", circuit_id: chosen_circuit } }
      assert_equal "Renamed", @event.reload.name
      assert_predicate request.reload, :pending?

      patch organizer_tournament_path(@event), params: { tournament: { circuit_id: "" } }
      assert_equal "canceled", request.reload.status
    end

    test "a request made before the circuit closed to others goes on when the settings are saved" do
      request = ask
      @circuit.update!(accepts_requests: false)

      patch organizer_tournament_path(@event), params: { tournament: { circuit_id: chosen_circuit } }
      assert_nil flash[:alert]
      assert_predicate request.reload, :pending?
    end

    private

    def ask
      patch organizer_tournament_path(@event), params: { tournament: { circuit_id: @circuit.id } }
      @event.circuit_requests.pending.sole
    end

    def chosen_circuit
      get edit_organizer_tournament_path(@event)
      css_select("select[name='tournament[circuit_id]'] option[selected]").first&.[]("value").to_s
    end
  end
end
