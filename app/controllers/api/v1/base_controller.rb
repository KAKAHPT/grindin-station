# frozen_string_literal: true

module Api
  module V1
    # Public, unauthenticated JSON for the stream kit: cached 30 s by anyone, validated by the event's
    # latest change, 120 requests a minute per address (no CDN in front). Draft and canceled events are not
    # found, whoever asks. Who comes with a key (ApiKeyReader) reads the same and more.
    class BaseController < ApplicationController
      include ApiKeyReader

      skip_before_action :require_authentication
      skip_forgery_protection
      # Publicly cached JSON: no locale cookie (Set-Cookie) and no per-visitor locale.
      skip_around_action :switch_locale
      # By the id of a good key, never by what was sent: invented keys share their address's count.
      rate_limit to: 120, within: 1.minute, by: -> { api_key&.id || request.remote_ip },
                 with: -> { render json: { error: "rate_limited" }, status: :too_many_requests }
      before_action :set_cache
      before_action :use_api_key

      rescue_from ActiveRecord::RecordNotFound do
        render json: { error: "not_found" }, status: :not_found
      end

      private

      # Thruster keeps the keyless answer: without Vary it would hand it to who comes with a key.
      def set_cache
        expires_in 30.seconds, public: api_key.nil?
        response.headers["Vary"] = "Authorization"
      end

      def find_feed_event!
        # An older link of the tournament (EventLink) still answers, so a stream overlay set up before keeps working.
        event = Tournament.at_link(params.expect(:slug)) or raise ActiveRecord::RecordNotFound
        raise ActiveRecord::RecordNotFound if event.hidden_from_public?

        event
      end

      # with: what the feed adds for a key. A key's answer has no validator of its own: Rack::ETag takes it from the
      # body, so a profile made private or a team left is a new answer at once.
      def render_feed(feed, **with)
        event = find_feed_event!
        updated = Feeds.last_change(event)
        return unless api_key || stale?(etag: [action_name, event.id, event.rounds_count, updated],
                                        last_modified: updated, public: true)

        render json: feed.call(event, updated: updated, **with)
      end
    end
  end
end
