# frozen_string_literal: true

# Sends a page opened on an old address of the site to the same page on the main one (301), so links, bookmarks
# and search results keep working after a move (owner, 2026-12-22: grindinstation.gg). Only GET and HEAD move:
# a form sent from an old page is served where it was sent (its session and CSRF token belong to that address).
# Paths that cannot follow a redirect stay too: the health check, Discord's interactions and the sign-in
# callbacks (the OAuth state lives in the old address's session), the API (clients drop the token on another
# host) and the browsers' CSP reports.
class OldHostRedirect
  KEEP = %r{\A/(?:up\z|discord/|auth/|organizer/discord/|api/|csp-reports)}

  def initialize(app, from:, to:)
    @app = app
    @to = to.to_s.strip.downcase
    @from = from.to_s.split(",").map { |host| host.strip.downcase }.reject { |host| host.empty? || host == @to }
  end

  def call(env)
    request = Rack::Request.new(env)
    return @app.call(env) unless moves?(request)

    headers = { "location" => "https://#{@to}#{request.fullpath}", "content-type" => "text/html",
                "cache-control" => "max-age=3600" }
    [301, headers, []]
  end

  private

  def moves?(request)
    !@to.empty? && (request.get? || request.head?) && @from.include?(request.host.to_s.downcase) &&
      !request.path.match?(KEEP)
  end
end
