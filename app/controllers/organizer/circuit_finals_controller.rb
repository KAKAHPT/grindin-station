# frozen_string_literal: true

module Organizer
  # The Final section of the organizer's circuit page (2026-12-17): invite the seats of the final, take a
  # player out of its list, put them back. Each answer goes back to the section; a refusal is the page's alert.
  class CircuitFinalsController < OrganizerController
    require_organizer

    rescue_from Circuits::Final::Refused do |refusal|
      redirect_to back, alert: t("organizer.circuits.final.refused.#{refusal.reason}")
    end

    rescue_from ActiveRecord::RecordNotFound do
      redirect_to organizer_circuits_path, alert: t("flash.alert.not_authorized_circuit")
    end

    def invite
      count = Circuits::Final::Invite.call(circuit, by: current_user)
      redirect_to back, notice: t("organizer.circuits.final.invited", count: count)
    end

    def remove
      player = circuit.circuit_standings.find_by!(player_id: params.expect(:player_id)).player
      Circuits::Final::Remove.call(circuit, player, by: current_user)
      redirect_to back, notice: t("organizer.circuits.final.removed", name: player.name)
    end

    def put_back
      player = circuit.final_removals.find_by!(player_id: params.expect(:player_id)).player
      Circuits::Final::PutBack.call(circuit, player, by: current_user)
      redirect_to back, notice: t("organizer.circuits.final.put_back", name: player.name)
    end

    private

    def circuit = @circuit ||= Circuit.for_organizer(current_organizer).find(params.expect(:circuit_id))
    def back = organizer_circuit_path(circuit, tab: "final", anchor: "circuit-final")
  end
end
