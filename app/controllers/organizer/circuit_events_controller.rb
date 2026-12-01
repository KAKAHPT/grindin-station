# frozen_string_literal: true

module Organizer
  # "Add existing event" on a circuit's organizer page: one of the organizer's own tournaments or leagues, already
  # created, joins the circuit (Circuits::Join; a finished one rebuilds the standings through
  # Event#rebuild_circuit_standings). An event in another of their circuits moves here.
  class CircuitEventsController < OrganizerController
    require_organizer

    def create
      circuit = Circuit.for_organizer(current_organizer).find(params.expect(:circuit_id))
      event = circuit.addable_events(current_organizer).find(params.expect(:event_id))
      Circuits::Join.call(event, circuit.id, by: current_user)
      redirect_to [:organizer, circuit], notice: t("organizer.circuits.add_existing.added", event: event.name)
    end
  end
end
