# frozen_string_literal: true

require "test_helper"
require "old_host_redirect"

# The site's address moves to grindinstation.gg (owner, 2026-12-22): a page opened on an old address answers 301 to
# the same page on the main one, so links, bookmarks and search results keep working. What cannot follow a
# redirect stays where it is: Discord's interactions and sign-in callbacks, the API, the health check, any POST.
class OldHostRedirectTest < ActiveSupport::TestCase
  APP = ->(_env) { [200, { "content-type" => "text/plain" }, ["served"]] }

  def call(path, host: "old.example.test", method: "GET", from: "old.example.test, www.example.gg", to: "example.gg")
    middleware = OldHostRedirect.new(APP, from: from, to: to)
    env = Rack::MockRequest.env_for("https://#{host}#{path}", method: method)
    status, headers, body = middleware.call(env)
    [status, headers, body.respond_to?(:join) ? body.join : body.to_a.join]
  end

  test "a page on an old address moves for good to the same page on the main one" do
    status, headers, = call("/t/porto-open?tab=standings")

    assert_equal 301, status
    assert_equal "https://example.gg/t/porto-open?tab=standings", headers["location"]
  end

  test "every old address in the list moves, whatever its case" do
    status, headers, = call("/events", host: "WWW.Example.GG")

    assert_equal 301, status
    assert_equal "https://example.gg/events", headers["location"]
  end

  test "HEAD moves too" do
    assert_equal 301, call("/", method: "HEAD").first
  end

  test "the main address and unknown ones are served as they are" do
    assert_equal "served", call("/events", host: "example.gg").last
    assert_equal "served", call("/events", host: "other.example.test").last
  end

  test "what cannot follow a redirect stays on the old address" do
    %w[/up /discord/interactions /auth/discord/callback?code=x /organizer/discord/callback?code=x
       /api/v1/organizers/kk/events /csp-reports].each do |path|
      assert_equal "served", call(path).last, path
    end
  end

  test "a form sent from an old page is served there, never redirected" do
    assert_equal "served", call("/session", method: "POST").last
  end

  test "with no list or no main address nothing moves" do
    assert_equal "served", call("/events", from: "").last
    assert_equal "served", call("/events", to: "").last
  end

  test "the main address never redirects to itself" do
    assert_equal "served", call("/events", host: "example.gg", from: "example.gg", to: "example.gg").last
  end

  test "it runs first, before the test site's password and everything else" do
    assert_equal OldHostRedirect, Rails.application.middleware.first.klass
  end
end
