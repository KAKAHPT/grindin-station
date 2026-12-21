# frozen_string_literal: true

module Api
  module V1
    # Public, unauthenticated JSON for the stream kit: cached 30 s by anyone, validated by the event's
    # latest change, 120 requests a minute per address (no CDN in front). Draft and canceled events are not
    # found, whoever asks.
    class BaseController < ApplicationController
      skip_before_action :require_authentication
      skip_forgery_protection
      # Publicly cached JSON: no locale cookie (Set-Cookie) and no per-visitor locale.
      skip_around_action :switch_locale
      rate_limit to: 120, within: 1.minute, by: -> { request.remote_ip },
                 with: -> { render json: { error: "rate_limited" }, status: :too_many_requests }
      before_action :set_cache

      rescue_from ActiveRecord::RecordNotFound do
        render json: { error: "not_found" }, status: :not_found
      end

      private

      def set_cache
        expires_in 30.seconds, public: true
      end

      def find_feed_event!
        # An older link of the tournament (EventLink) still answers, so a stream overlay set up before keeps working.
        event = Tournament.at_link(params.expect(:slug)) or raise ActiveRecord::RecordNotFound
        raise ActiveRecord::RecordNotFound if event.state.in?(PublicEvent::HIDDEN_STATES)

        event
      end

      def render_feed(feed)
        event = find_feed_event!
        updated = Feeds.last_change(event)
        return unless stale?(etag: [action_name, event.id, event.rounds_count, updated], last_modified: updated,
                             public: true)

        render json: feed.call(event, updated: updated)
      end
    end
  end
end
