# frozen_string_literal: true

module StreamKit
  # The dock's own session (StreamKit::Dock): its cookie only goes to /stream/dock and opens nothing else of the site.
  # Every request that changes something carries the header X-Stream-Kit, which another site's page cannot send without
  # asking first, and comes from this site: that stands in for the form token, which would grow old on a dock left open
  # for a whole weekend.
  module DockSession
    extend ActiveSupport::Concern

    COOKIE = :gs_dock
    HEADER = "X-Stream-Kit"

    included do
      skip_forgery_protection
      before_action :only_from_the_dock, unless: -> { request.get? || request.head? }
    end

    private

    def dock
      return @dock if defined?(@dock)

      @dock = Dock.for_token(cookies.signed[COOKIE])&.tap(&:seen!)
      Current.session = nil
      @dock
    end

    def require_dock
      render json: { phase: "signed_out" }, status: :unauthorized unless dock
    end

    # Signing in again on the same browser takes the old one's place.
    def open_dock!(user)
      dock&.destroy
      @dock, token = Dock.open!(user: user, device: Dock.device_name(request.user_agent))
      cookies.signed[COOKIE] = { value: token, httponly: true, same_site: :lax, path: "/stream/dock",
                                 expires: Dock::LIFETIME }
      Audit.record(:sign_in, actor: user, subject: user, via: "stream_dock")
      @dock
    end

    def close_dock!
      dock&.destroy
      cookies.delete(COOKIE, path: "/stream/dock")
    end

    def only_from_the_dock
      origin = request.headers["Origin"]
      ours = request.headers[HEADER].present? && (origin.blank? || origin == request.base_url)
      head :not_found unless ours
    end
  end
end
