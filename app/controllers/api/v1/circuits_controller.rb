# frozen_string_literal: true

module Api
  module V1
    # With a key: GET /api/v1/organizers/:handle/circuits and /api/v1/circuits/:id/standings. Not of an organizer kept
    # off the site, suspended or removed.
    class CircuitsController < BaseController
      before_action :need_api_key

      def index
        organizer = EventOrganizer.at_handle!(params.expect(:handle))
        circuits = Circuit.shown.for_organizer(organizer).order(created_at: :desc, id: :asc).to_a
        render json: Feeds::Circuits.call(organizer, circuits: circuits, base_url: request.base_url)
      end

      def standings
        circuit = Circuit.shown.find(params.expect(:id))
        raise ActiveRecord::RecordNotFound unless circuit.event_organizer.reachable?

        render json: Feeds::CircuitStandings.call(circuit, base_url: request.base_url, **key_profiles)
      end
    end
  end
end
