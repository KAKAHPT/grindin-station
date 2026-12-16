# frozen_string_literal: true

module Admin
  # Take a tournament off the Road to Euro (to=out) or put it back (to=in), from the Road page (owner, 2026-12-16).
  # A tournament taken off counts nowhere on the page; its holders stay stored. Back to the list the admin was on;
  # nothing is changed or audited when it is already so.
  class RoadEventsController < BaseController
    ACTIONS = { "out" => "road_event_excluded", "in" => "road_event_included" }.freeze

    def update
      event = Tournament.where.not(road_ticket_count: nil).find(params.expect(:id))
      move(event)
      redirect_to road_path(Road.back_params(params)), notice: t("road.page.admin.#{direction}", event: event.name)
    end

    private

    def move(event)
      excluded = direction == "out"
      return if event.road_excluded == excluded

      event.update_columns(road_excluded: excluded) # rubocop:disable Rails/SkipsModelValidations
      Audit.record(ACTIONS.fetch(direction), subject: event, event: event)
    end

    def direction
      raise ActionController::RoutingError, "Not Found" unless ACTIONS.key?(params[:to])

      params[:to]
    end
  end
end
