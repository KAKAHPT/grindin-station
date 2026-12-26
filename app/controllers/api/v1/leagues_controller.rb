# frozen_string_literal: true

module Api
  module V1
    # GET /api/v1/leagues/:slug/live: a league's standings, every settled game and its cut (see Feeds::LeagueLive).
    # Read by cedhpt.com's server for its ECL Live page.
    class LeaguesController < BaseController
      before_action :set_league

      def live
        updated = [Feeds.last_change(@league), @league.league_tables.maximum(:updated_at)].compact.max
        return unless api_key || stale?(etag: [action_name, @league.id, @league.rounds.count, updated],
                                        last_modified: updated, public: true)

        render json: Feeds::LeagueLive.call(@league, updated: updated, base_url: request.base_url, **key_profiles)
      end

      private

      def set_league
        @league = League.at_link(params.expect(:slug))
        raise ActiveRecord::RecordNotFound if @league.nil? || @league.hidden_from_public?
      end
    end
  end
end
