# frozen_string_literal: true

module NoInternet
  # The rules the computer runs (Bundle), the same for every event: asked again only when they changed.
  class BundlesController < DataController
    rate_limit to: 60, within: 1.minute, by: -> { current_user&.id || request.remote_ip }, with: LIMIT

    skip_before_action :never_stored

    def show
      raise ActiveRecord::RecordNotFound unless current_user.staff?

      render json: Bundle.text if stale?(etag: Bundle.digest, public: false)
    end
  end
end
