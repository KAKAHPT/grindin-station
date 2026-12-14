# frozen_string_literal: true

module Discord
  # POST /discord/interactions: every slash command and button press of the Grindin bot, sent by Discord. No
  # session, cookie or CSRF: the request is trusted only when Discord's signature verifies (Discord::Signature);
  # without the bot's keys on this site the address is not found. Discord waits three seconds at most, so slow
  # work answers "deferred" and finishes in a job.
  class InteractionsController < ApplicationController
    PING = 1

    skip_before_action :require_authentication
    skip_forgery_protection
    skip_around_action :switch_locale
    rate_limit to: 300, within: 1.minute, by: -> { request.remote_ip },
               with: -> { head :too_many_requests }
    before_action :configured!
    before_action :signed!

    def create
      payload = JSON.parse(request.raw_post)
      return render(json: { type: PING }) if payload["type"] == PING

      render json: Discord::Router.call(payload, base_url: request.base_url)
    rescue JSON::ParserError
      head :bad_request
    end

    private

    def configured!
      head :not_found unless Discord.configured?
    end

    def signed!
      return if Discord::Signature.valid?(body: request.raw_post, timestamp: request.headers["X-Signature-Timestamp"],
                                          signature: request.headers["X-Signature-Ed25519"])

      head :unauthorized
    end
  end
end
