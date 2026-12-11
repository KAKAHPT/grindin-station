# frozen_string_literal: true

module Eurostaff
  # A site admin picks a TO and sees Eurostaff as that TO does, read only; no role (or an unknown one) stops it.
  class ViewingController < BaseController
    skip_before_action :read_only_view

    def update
      return not_found unless Current.user.admin?

      session[:euro_viewing_as] = Euro::Role.active.find_by(id: params[:role_id].to_s)&.id
      redirect_to eurostaff_root_path
    end
  end
end
