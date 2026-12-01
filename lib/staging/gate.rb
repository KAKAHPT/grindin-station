# frozen_string_literal: true

module Staging
  # HTTP Basic in front of the whole test site (pages, assets, uploads, API, cable), so nothing of it is public.
  # /up stays open for the kamal-proxy health check; robots.txt tells crawlers to stay away; every answer carries
  # X-Robots-Tag. Off staging the request goes straight through.
  class Gate
    REALM = 'Basic realm="Grindin Station staging"'
    ROBOTS = "User-agent: *\nDisallow: /\n"
    NOINDEX = "noindex, nofollow"

    def initialize(app)
      @app = app
    end

    def call(env)
      return @app.call(env) unless Staging.on?

      status, headers, body =
        case env["PATH_INFO"]
        when "/up" then @app.call(env)
        when "/robots.txt" then [200, { "content-type" => "text/plain" }, [ROBOTS]]
        else allowed?(env) ? @app.call(env) : refuse
        end
      headers["x-robots-tag"] = NOINDEX
      [status, headers, body]
    end

    private

    def allowed?(env)
      auth = Rack::Auth::Basic::Request.new(env)
      return false unless auth.provided? && auth.basic?

      user, password = auth.credentials
      # Both compared every time (no early exit on a wrong name).
      [
        ActiveSupport::SecurityUtils.secure_compare(user.to_s, USER),
        ActiveSupport::SecurityUtils.secure_compare(password.to_s, Staging.password)
      ].all? && Staging.password.present?
    end

    def refuse
      [401, { "content-type" => "text/plain", "www-authenticate" => REALM }, ["Test site: password required\n"]]
    end
  end
end
