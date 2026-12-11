# frozen_string_literal: true

module Eurostaff
  # The profile a person uses here: one of their own roles, or (a site admin) the site admin's. Anything else
  # means the highest: the site admin's for an admin, their first role for everyone else. Choosing a profile ends
  # looking as another TO.
  class ActingController < BaseController
    skip_before_action :read_only_view

    def update
      session.delete(:euro_viewing_as)
      session[:euro_acting_as] = picked
      redirect_to eurostaff_root_path
    end

    private

    def picked
      own = Euro::Role.for(Current.user).find { |role| role.id == params[:role_id].to_s }
      own&.id || (Euro::Access::ADMIN if Current.user.admin?)
    end
  end
end
