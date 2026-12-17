# frozen_string_literal: true

module Circuits
  # What an event's Circuit field does once the event is saved: blank leaves the circuit; one of the event organizer's
  # own circuits joins at once; another organizer's circuit open to requests sends a request (the event stays out
  # until its owner approves); any other circuit is refused. A pending request is replaced by any other choice.
  # Returns :left, :joined, :requested, :unchanged or :refused.
  class Join
    def self.call(event, circuit_id, by:) = new(event, circuit_id, by).call

    def initialize(event, circuit_id, by)
      @event = event
      @circuit = Circuit.find_by(id: circuit_id) if circuit_id.present?
      @by = by
      @pending = event.circuit_requests.pending.first
    end

    def call
      return leave if @circuit.nil?
      return join if @circuit.event_organizer_id == @event.event_organizer_id
      return :refused unless @circuit.accepts_requests?
      return :unchanged if @event.circuit_id == @circuit.id || @pending&.circuit_id == @circuit.id

      request
    end

    private

    def leave
      @pending&.cancel!
      return :unchanged if @event.circuit_id.nil?

      @event.update!(circuit: nil)
      :left
    end

    # The circuit's own final never joins it (Circuit#final_event).
    def join
      return :refused if @circuit.final_event_id == @event.id

      @pending&.cancel!
      @event.update!(circuit: @circuit) unless @event.circuit_id == @circuit.id
      :joined
    end

    def request
      @pending&.cancel!
      request = CircuitRequest.create!(circuit: @circuit, event: @event, requested_by: @by)
      Audit.record("circuit_request_sent", actor: @by, subject: request, event: @event, circuit_id: @circuit.id)
      Notify.create_for([@circuit.event_organizer.user_id], kind: "circuit_request_received", subject: request)
      :requested
    end
  end
end
