# frozen_string_literal: true

module Admin
  # Take a tournament off the Road to Euro (to=out) or put it back (to=in), from the Road page (owner, 2026-12-16).
  # A tournament taken off counts nowhere on the page; its holders stay stored.
  class RoadEventsController < BaseController
    ACTIONS = { "out" => "road_event_excluded", "in" => "road_event_included" }.freeze

    def update
      event = Tournament.where.not(road_ticket_count: nil).find(params.expect(:id))
      event.update_columns(road_excluded: direction == "out") # rubocop:disable Rails/SkipsModelValidations
      Audit.record(ACTIONS.fetch(direction), subject: event, event: event)
      redirect_to road_path, notice: t("road.page.admin.#{direction}", event: event.name)
    end

    private

    def direction
      raise ActionController::RoutingError, "Not Found" unless ACTIONS.key?(params[:to])

      params[:to]
    end
  end
end
