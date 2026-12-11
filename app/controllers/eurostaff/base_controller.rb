# frozen_string_literal: true

module Eurostaff
  # Eurostaff (/eurostaff): the championship's backstage. Opens on the viewer's own role (the highest, or the one
  # they switched to); anyone without a role who is not a site admin gets the normal 404 page.
  class BaseController < ApplicationController
    layout "eurostaff"
    before_action :require_staff
    helper_method :access, :championship

    private

    def access
      @access ||= Euro::Access.new(Current.user, acting_as: session[:euro_acting_as])
    end

    def championship = @championship ||= Euro::Championship.current

    def require_staff = (not_found unless access.staff?)

    def not_found = raise(ActionController::RoutingError, "Not Found")
  end
end
