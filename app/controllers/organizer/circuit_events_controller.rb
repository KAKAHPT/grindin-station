# frozen_string_literal: true

module Organizer
  # The organizer's own events on a circuit's organizer page. "Add existing event": a tournament or league already
  # created joins the circuit (Circuits::Join; one in another of their circuits moves here). "Remove from circuit":
  # it leaves. A finished one rebuilds the standings either way (Event#rebuild_circuit_standings).
  class CircuitEventsController < OrganizerController
    require_organizer

    def create
      circuit = Circuit.for_organizer(current_organizer).find(params.expect(:circuit_id))
      event = circuit.addable_events(current_organizer).find(params.expect(:event_id))
      Circuits::Join.call(event, circuit.id, by: current_user)
      redirect_to [:organizer, circuit], notice: t("organizer.circuits.add_existing.added", event: event.name)
    end

    def destroy
      circuit = Circuit.for_organizer(current_organizer).find(params.expect(:circuit_id))
      event = circuit.events.where(event_organizer: current_organizer).find(params.expect(:id))
      Circuits::Join.call(event, nil, by: current_user)
      redirect_to [:organizer, circuit], notice: t("organizer.circuit_requests.removed", event: event.name)
    end
  end
end
