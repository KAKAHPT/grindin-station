# frozen_string_literal: true

require "test_helper"

module Organizer
  # The whole path: the owner opens a circuit to requests; another organizer asks from the event form; the owner
  # approves or declines on the circuit page; the asker can cancel; the owner can remove an approved event.
  class CircuitRequestsTest < ActionDispatch::IntegrationTest
    setup do
      @owner = User.create!(name: "Circuit Owner", email_address: "owner-flow@example.com", password: "password123")
      @owner.initialize_organizer
      @circuit = Circuit.create!(name: "National", event_organizer: @owner.event_organizer)
      @asker = users(:organizer_user)
      @event = events(:small_tournament)
    end

    def sign_in(user)
      delete session_path(Session.last) if Session.any? && response
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def open_circuit
      sign_in @owner
      patch organizer_circuit_path(@circuit), params: { circuit: { accepts_requests: "1" } }
      assert @circuit.reload.accepts_requests?
    end

    def ask
      sign_in @asker
      patch organizer_tournament_path(@event), params: { tournament: { circuit_id: @circuit.id } }
      @event.circuit_requests.pending.sole
    end

    test "the circuit form switches requests on" do
      sign_in @owner
      get edit_organizer_circuit_path(@circuit)
      assert_select "input[type=checkbox][name='circuit[accepts_requests]']"
      open_circuit
      get organizer_circuit_path(@circuit)
      assert_select "#circuit-requests h2 + p", text: "You approve or decline each request."
    end

    test "the event form offers open circuits apart from the organizer's own, and asking leaves the event out" do
      open_circuit
      sign_in @asker

      get edit_organizer_tournament_path(@event)
      assert_select "select[name='tournament[circuit_id]'] optgroup option[value=?]", @circuit.id

      request = ask
      assert_redirected_to organizer_tournament_path(@event)
      assert_nil @event.reload.circuit
      follow_redirect!
      get edit_organizer_tournament_path(@event)
      assert_select "[data-circuit-pending] a[data-turbo-method=delete][href=?]",
                    organizer_circuit_request_path(request)
    end

    test "a circuit not open to requests is refused" do
      sign_in @asker
      patch organizer_tournament_path(@event), params: { tournament: { circuit_id: @circuit.id } }

      assert_nil @event.reload.circuit
      assert_empty @event.circuit_requests
      assert_equal I18n.t("flash.alert.circuit_refused"), flash[:alert]
    end

    test "the owner sees the request and approves it; the event joins" do
      open_circuit
      request = ask
      sign_in @owner

      get organizer_circuit_path(@circuit)
      assert_select "[data-circuit-requests] [data-circuit-request='#{request.id}']", text: /#{@event.name}/

      patch approve_organizer_circuit_request_path(request)
      assert_redirected_to organizer_circuit_path(@circuit, tab: "requests")
      assert_equal @circuit, @event.reload.circuit

      get organizer_circuit_path(@circuit)
      assert_select "[data-circuit-guest-event='#{@event.id}']"
    end

    test "the owner's notification names the event and circuit and leads to the circuit page" do
      open_circuit
      ask
      sign_in @owner

      get notifications_path

      assert_select "a[href=?]", organizer_circuit_path(@circuit, tab: "requests"), text: /#{@event.name}.*National/
    end

    test "the owner declines; the event stays out" do
      open_circuit
      request = ask
      sign_in @owner

      patch decline_organizer_circuit_request_path(request)

      assert_nil @event.reload.circuit
      assert_equal "declined", request.reload.status
    end

    test "only the circuit's owner decides, only the event's organizer cancels" do
      open_circuit
      request = ask

      patch approve_organizer_circuit_request_path(request) # still signed in as the asker
      assert_response :not_found
      assert request.reload.pending?

      sign_in @owner
      delete organizer_circuit_request_path(request)
      assert_response :not_found
      assert request.reload.pending?

      sign_in @asker
      delete organizer_circuit_request_path(request)
      assert_equal "canceled", request.reload.status
    end

    test "the owner removes an approved event from the circuit" do
      open_circuit
      ask.approve!(by: @owner)
      sign_in @owner

      patch remove_event_organizer_circuit_path(@circuit, event_id: @event.id)

      assert_redirected_to organizer_circuit_path(@circuit)
      assert_nil @event.reload.circuit
    end
  end
end
