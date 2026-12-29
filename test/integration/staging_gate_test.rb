# frozen_string_literal: true

require "test_helper"

# The entry gate of the test site (staging.grindin.cedhpt.com), driven directly as Rack middleware.
class StagingGateTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
  PASSWORD = "correct-horse-staple"

  setup do
    @previous = %w[GS_STAGING STAGING_PASSWORD].index_with { |key| ENV.fetch(key, nil) }
    ENV["GS_STAGING"] = "1"
    ENV["STAGING_PASSWORD"] = PASSWORD
    @request = Rack::MockRequest.new(Staging::Gate.new(->(_env) { [200, {}, ["ok"]] }))
  end

  teardown { @previous.each { |key, value| ENV[key] = value } }

  def basic(user, password) = { "HTTP_AUTHORIZATION" => "Basic #{Base64.strict_encode64("#{user}:#{password}")}" }

  test "every address asks for the password" do
    ["/", "/assets/application.css", "/rails/active_storage/blobs/x", "/api/v1/events/x/info", "/cable"].each do |path|
      response = @request.get(path)
      assert_equal 401, response.status, path
      assert_equal 'Basic realm="Grindin Station staging"', response.headers["www-authenticate"]
      assert_equal "noindex, nofollow", response.headers["x-robots-tag"]
      assert_not_equal "ok", response.body
    end
  end

  # An iPhone plays a film through its own media loader, which sends neither the password nor the pass cookie, so the
  # landing's films and their stills (public on the real site anyway) are served without them (2026-12-14).
  test "the site's films and their stills pass without the password; nothing else under them does" do
    %w[/videos/home-tour-6.mp4 /videos/home-tour-6.jpg].each do |path|
      response = @request.get(path)
      assert_equal 200, response.status, path
      assert_equal "ok", response.body
      assert_equal "noindex, nofollow", response.headers["x-robots-tag"]
    end

    %w[/videos/ /videos/x.html /videos/../t/x /videos/a/b.mp4 /videos/x.mp4.html /x/videos/a.mp4
       /videos/X.mp4].each do |path|
      assert_equal 401, @request.get(path).status, path
    end
  end

  # Discord posts the bot's interactions without the password; the app checks Discord's signature itself
  # (Discord::Signature), so only that one address passes (2026-12-14).
  test "what a phone asks for by itself passes without the password; pages and other files do not" do
    %w[/manifest.webmanifest /service-worker.js /icon.png /icon-192.png /apple-touch-icon.png].each do |path|
      assert_equal 200, @request.get(path).status, path
    end
    %w[/manifest.webmanifest/x /account /icon.svg /account/phone-notices].each do |path|
      assert_equal 401, @request.get(path).status, path
    end
  end

  test "the API opens to a key that works, only to read and only there" do
    key = ApiKey.create!(name: "Shop")
    header = { "HTTP_AUTHORIZATION" => "Bearer #{key.make!}" }

    assert_equal 200, @request.get("/api/v1/events/x/info", header).status
    assert_equal 401, @request.post("/api/v1/events/x/info", header).status
    # Every address /developers names, so a new one is not left at the door.
    ApplicationController.helpers.api_addresses.each do |name, path|
      assert_equal 200, @request.get(path.gsub(/{\w+}/, "x"), header).status, name.to_s
    end
    ["/", "/account", "/api/v1/admin/summary", "/api/v1/cedhpt_links/me", "/api/v1/tournaments/x"].each do |path|
      assert_equal 401, @request.get(path, header).status, path
    end
    assert_equal 401, @request.get("/api/v1/events/x/info", "HTTP_AUTHORIZATION" => "Bearer gs_#{'x' * 32}").status
    Features.switch!(:api, false)

    assert_equal 401, @request.get("/api/v1/events/x/info", header).status
    Features.switch!(:api, true)

    assert_equal 200, @request.get("/api/v1/events/x/info", header).status
    key.take!

    assert_equal 401, @request.get("/api/v1/events/x/info", header).status
  end

  test "Discord's interactions pass without the password; nothing else under /discord does" do
    assert_equal 200, @request.post("/discord/interactions").status
    assert_equal 401, @request.get("/discord/interactions/x").status
    assert_equal 401, @request.post("/discord").status
  end

  test "the right name and password let the request through, still marked noindex" do
    response = @request.get("/", basic(Staging::USER, PASSWORD))

    assert_equal 200, response.status
    assert_equal "ok", response.body
    assert_equal "noindex, nofollow", response.headers["x-robots-tag"]
  end

  test "the right password leaves a 30-day pass, so a phone that forgets the password is not asked again" do
    response = @request.get("/", basic(Staging::USER, PASSWORD))
    cookie = response.headers["set-cookie"]

    assert_match(/\Astaging_pass=\h{64}; /, cookie)
    assert_match(/max-age=#{30.days.to_i}/i, cookie)
    assert_match(/secure/i, cookie)
    assert_match(/httponly/i, cookie)
    assert_match(/samesite=lax/i, cookie)

    pass = cookie[/\Astaging_pass=[^;]+/]
    again = @request.get("/t/x/pairings", "HTTP_COOKIE" => pass)
    assert_equal 200, again.status
    assert_equal "ok", again.body
    assert_nil again.headers["set-cookie"]
  end

  test "a forged pass, or one from an old password, is refused" do
    pass = @request.get("/", basic(Staging::USER, PASSWORD)).headers["set-cookie"][/\Astaging_pass=[^;]+/]

    assert_equal 401, @request.get("/", "HTTP_COOKIE" => "staging_pass=#{'0' * 64}").status
    ENV["STAGING_PASSWORD"] = "another-long-password"
    assert_equal 401, @request.get("/", "HTTP_COOKIE" => pass).status
  end

  test "a wrong password or name is refused" do
    assert_equal 401, @request.get("/", basic(Staging::USER, "correct-horse-stapl3")).status
    assert_equal 401, @request.get("/", basic("admin", PASSWORD)).status
    assert_equal 401, @request.get("/", basic(Staging::USER, "")).status
  end

  test "the health check and robots.txt need no password" do
    assert_equal 200, @request.get("/up").status
    assert_equal "ok", @request.get("/up").body

    robots = @request.get("/robots.txt")
    assert_equal 200, robots.status
    assert_equal "User-agent: *\nDisallow: /\n", robots.body
  end

  # Thruster, in front of Rails, keeps public answers.
  test "what the password opened is kept by the browser only" do
    app = ->(_env) { [200, { "cache-control" => "public, max-age=31536000, immutable" }, ["ok"]] }
    request = Rack::MockRequest.new(Staging::Gate.new(app))
    first = request.get("/assets/a.css", basic(Staging::USER, PASSWORD))
    again = request.get("/assets/a.css", "HTTP_COOKIE" => first.headers["set-cookie"][/\Astaging_pass=[^;]+/])

    assert_equal ["private, max-age=31536000, immutable"], [first, again].map { |r| r.headers["cache-control"] }.uniq
    assert_equal "public, max-age=31536000, immutable", request.get("/icon.png").headers["cache-control"]
    ENV["GS_STAGING"] = nil
    assert_equal "public, max-age=31536000, immutable", request.get("/assets/a.css").headers["cache-control"]
  end

  test "off staging the gate does nothing" do
    ENV["GS_STAGING"] = nil
    response = @request.get("/")

    assert_equal 200, response.status
    assert_nil response.headers["x-robots-tag"]
  end
end
