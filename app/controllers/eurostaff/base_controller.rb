# frozen_string_literal: true

module Eurostaff
  # Eurostaff (/eurostaff): the championship's backstage. Opens on the viewer's own role (the highest, or the one
  # they switched to); anyone without a role who is not a site admin gets the normal 404 page.
  class BaseController < ApplicationController
    layout "eurostaff"
    before_action :require_staff
    helper_method :access, :championship, :waiting
    rescue_from Euro::Refused, with: :refused_step

    private

    def access
      @access ||= Euro::Access.new(Current.user, acting_as: session[:euro_acting_as])
    end

    def championship = @championship ||= Euro::Championship.current

    def waiting = @waiting ||= Euro::Waiting.new(access)

    # A step the rules say no to: back to the page it came from, with the reason.
    def refused_step(error)
      redirect_to refused_path, alert: error.message_for_people
    end

    def refused_path = eurostaff_root_path

    # The circuit events this person sees: the Final TO all of them, a country TO their own and their regional
    # TOs', a regional TO their own.
    def visible_events
      return Euro::Event.all if access.final?

      Euro::Event.where(role: [access.role, *(access.role.regionals if access.country_to?)])
    end

    def require_staff = (not_found unless access.staff?)

    def not_found = raise(ActionController::RoutingError, "Not Found")
  end
end
