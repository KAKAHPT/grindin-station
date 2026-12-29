# frozen_string_literal: true

module Organizer
  # A pending request from another organizer's event to join a circuit (CircuitRequest): only the circuit's owner
  # approves or declines it; only the event's organizers (its owner or a Staff organizer) cancel it. Anyone else gets
  # not found.
  class CircuitRequestsController < OrganizerController
    require_organizer only: %i[approve decline]
    public_actions :destroy

    def approve
      request = owned_request
      request.approve!(by: current_user)
      redirect_to organizer_circuit_path(request.circuit, tab: "requests"),
                  notice: t("organizer.circuit_requests.approved", event: request.event.name)
    end

    def decline
      request = owned_request
      request.decline!(by: current_user)
      redirect_to organizer_circuit_path(request.circuit, tab: "requests"),
                  notice: t("organizer.circuit_requests.declined", event: request.event.name)
    end

    def destroy
      request = CircuitRequest.pending.find(params.expect(:id))
      raise ActiveRecord::RecordNotFound unless staff_role(request.event) == "organizer"

      request.cancel!
      redirect_to edit_polymorphic_path([:organizer, request.event.becomes(request.event.class)]),
                  notice: t("organizer.circuit_requests.canceled")
    end

    private

    def owned_request
      CircuitRequest.pending.joins(:circuit).where(circuits: { event_organizer_id: current_organizer.id })
        .find(params.expect(:id))
    end
  end
end
