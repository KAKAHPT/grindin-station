# frozen_string_literal: true

module Api
  module V1
    # With a key: GET /api/v1/players/:handle, a public profile and its results (Feeds::PlayerResults). Any other
    # profile is not found, as on the site.
    class PlayersController < BaseController
      before_action :need_api_key

      def show
        user = User.find_by!(handle: params.expect(:handle))
        raise ActiveRecord::RecordNotFound unless user.profile_visible_to?(nil)

        render json: Feeds::PlayerResults.call(user, base_url: request.base_url)
      end
    end
  end
end
