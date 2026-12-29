# frozen_string_literal: true

module Staging
  # HTTP Basic in front of the whole test site (pages, assets, uploads, API, cable), so nothing of it is public.
  # The right password also leaves a 30-day pass cookie (a keyed hash of the password, so a new password voids it):
  # phones forget Basic credentials whenever the browser is put away, and asked again on every visit.
  # /up stays open for the kamal-proxy health check; robots.txt tells crawlers to
  # stay away; every answer carries X-Robots-Tag. Off staging the request goes straight through.
  class Gate
    REALM = 'Basic realm="Grindin Station staging"'
    ROBOTS = "User-agent: *\nDisallow: /\n"
    NOINDEX = "noindex, nofollow"
    PASS_COOKIE = "staging_pass"
    PASS_AGE = 30 * 24 * 60 * 60
    # The landing's films and their stills (public/videos, public on the real site too): an iPhone fetches a film
    # through its own media loader, which sends neither Basic credentials nor the pass cookie, so behind the gate they
    # never played there.
    FILM = %r{\A/videos/[a-z0-9-]+\.(?:mp4|jpg)\z}
    # What a phone asks for by itself to put the site on its Home Screen and show notices, without the password.
    PHONE = %r{\A/(?:manifest\.webmanifest|service-worker\.js|icon(?:-192)?\.png|apple-touch-icon\.png)\z}
    # Discord posts the bot's interactions without the password; the app verifies Discord's signature itself.
    DISCORD = "/discord/interactions"
    # OBS has nowhere to type the password (2026-12-24). The addresses the site gives it carry an entry
    # (Staging.stream_address) that opens these pages with their files, pictures and cable, not the rest of the site.
    STREAM_COOKIE = "staging_stream"
    STREAM_PAGE = %r{\A/stream/(?:dock|live|live/caster)\z}
    STREAM = %r{\A/(?:cable|stream/(?:dock|live)(?:/[\w/-]+)?|assets/.+|
                      rails/active_storage/(?:blobs|representations|disk)/.+)\z}x

    # The API read with a key (ApiKey) that works: it comes in the header the password would use.
    API = %r{\A/api/v1/(?:tournaments\z|(?:events|organizers|leagues|circuits|players)/)}

    def initialize(app)
      @app = app
    end

    def call(env)
      return @app.call(env) unless Staging.on?

      status, headers, body =
        case env["PATH_INFO"]
        when "/up", FILM, PHONE, DISCORD then @app.call(env)
        when "/robots.txt" then [200, { "content-type" => "text/plain" }, [ROBOTS]]
        else enter(env)
        end
      headers["x-robots-tag"] = NOINDEX
      [status, headers, body]
    end

    private

    def enter(env)
      return kept_private(@app.call(env)) if cookie?(env, PASS_COOKIE, Staging.pass)
      return admit(env, PASS_COOKIE, Staging.pass) if allowed?(env)
      return kept_private(@app.call(env)) if api_key?(env)
      # Renewed as the page asks for its news: an OBS left open for more than 30 days keeps its pictures.
      return admit(env, STREAM_COOKIE, Staging.stream_entry) if stream_entry?(env) || stream_pass?(env)

      refuse
    end

    def admit(env, cookie, key)
      status, headers, body = kept_private(@app.call(env))
      Rack::Utils.set_cookie_header!(headers, cookie, value: key, max_age: PASS_AGE, path: "/",
                                                      secure: true, httponly: true, same_site: :lax)
      [status, headers, body]
    end

    # What needed the password is for this browser only, never for a shared copy (Thruster's).
    def kept_private(answer)
      cache = answer[1]["cache-control"]
      answer[1]["cache-control"] = cache.sub(/\bpublic\b/, "private") if cache
      answer
    end

    def cookie?(env, name, key) = same?(Rack::Request.new(env).cookies[name], key)

    def stream_pass?(env)
      STREAM.match?(env["PATH_INFO"]) && cookie?(env, STREAM_COOKIE, Staging.stream_entry)
    end

    # One of the pages OBS opens, with the entry in its address.
    def stream_entry?(env)
      return false unless env["REQUEST_METHOD"] == "GET" && STREAM_PAGE.match?(env["PATH_INFO"])

      same?(env["QUERY_STRING"], "#{Staging::STREAM_ENTRY}=#{Staging.stream_entry}")
    end

    def api_key?(env)
      return false unless %w[GET HEAD].include?(env["REQUEST_METHOD"]) && API.match?(env["PATH_INFO"])

      token = env["HTTP_AUTHORIZATION"].to_s[/\ABearer (\S+)\z/, 1]
      token.present? && Features.on?(:api) && ApiKey.for(token).present?
    ensure
      Current.reset # the switches read here, before the request has begun
    end

    def same?(given, key)
      Staging.password.present? && ActiveSupport::SecurityUtils.secure_compare(given.to_s, key)
    end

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
