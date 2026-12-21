# frozen_string_literal: true

module Admin
  # The × on a line of the Overview's Waiting for you (owner on a phone, 2026-12-21): puts that line away for this
  # admin until something newer waits there. The requests themselves are not touched.
  class WaitingDismissalsController < BaseController
    def create
      kind = Waiting::KINDS.find { |name| name.to_s == params[:kind].to_s }
      raise ActionController::RoutingError, "Not Found" unless kind

      ActivityDismissal.dismiss!(Current.user, Waiting.dismissal_key(kind))
      redirect_to admin_root_path
    end
  end
end
