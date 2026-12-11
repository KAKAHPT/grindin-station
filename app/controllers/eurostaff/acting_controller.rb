# frozen_string_literal: true

module Eurostaff
  # A person with two roles picks the one they act in; anything that is not one of their own means the highest.
  class ActingController < BaseController
    def update
      picked = access.roles.find { |role| role.id == params[:role_id].to_s }
      session[:euro_acting_as] = picked&.id
      redirect_to eurostaff_root_path
    end
  end
end
