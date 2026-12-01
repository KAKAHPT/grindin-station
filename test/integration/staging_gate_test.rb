# frozen_string_literal: true

require "test_helper"

# The entry gate of the test site (staging.grindin.cedhpt.com), driven directly as Rack middleware.
class StagingGateTest < ActiveSupport::TestCase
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

  test "the right name and password let the request through, still marked noindex" do
    response = @request.get("/", basic(Staging::USER, PASSWORD))

    assert_equal 200, response.status
    assert_equal "ok", response.body
    assert_equal "noindex, nofollow", response.headers["x-robots-tag"]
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

  test "off staging the gate does nothing" do
    ENV["GS_STAGING"] = nil
    response = @request.get("/")

    assert_equal 200, response.status
    assert_nil response.headers["x-robots-tag"]
  end
end
