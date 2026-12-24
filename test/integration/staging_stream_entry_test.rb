# frozen_string_literal: true

require "test_helper"

# OBS has nowhere to type the password (owner, 2026-12-24): the addresses the site gives it carry an entry.
class StagingStreamEntryTest < ActiveSupport::TestCase
  setup do
    @previous = %w[GS_STAGING STAGING_PASSWORD].index_with { |key| ENV.fetch(key, nil) }
    ENV["GS_STAGING"] = "1"
    ENV["STAGING_PASSWORD"] = "correct-horse-staple"
    @request = Rack::MockRequest.new(Staging::Gate.new(->(_env) { [200, {}, ["ok"]] }))
  end

  teardown { @previous.each { |key, value| ENV[key] = value } }

  test "the entry in OBS's addresses opens the Stream Kit's pages and what they need, nothing else" do
    cookie = nil
    %w[/stream/dock /stream/live /stream/live/caster].each do |path|
      assert_equal 401, @request.get(path).status, path
      response = @request.get(Staging.stream_address("http://x.test#{path}"))
      assert_equal 200, response.status, path
      cookie = response.headers["set-cookie"][/\Astaging_stream=\h{64}/]
    end

    %w[/stream/dock /stream/dock/state /stream/live/state /stream/live/caster /cable /assets/stream/live.js
       /rails/active_storage/representations/redirect/x/y/z.png].each do |path|
      assert_equal 200, @request.get(path, "HTTP_COOKIE" => cookie).status, path
    end
    %w[/ /organizer/stream-kit /admin /stream /stream/dockx /stream/dock/../../admin /api/v1/events /cable/x
       /rails/active_storage/direct_uploads /x/assets/a.css].each do |path|
      assert_equal 401, @request.get(path, "HTTP_COOKIE" => cookie).status, path
    end
  end

  test "the entry is worth nothing on another page, wrong, as the other cookie, or with an old password" do
    entry = Staging.stream_address("")
    key = Staging.stream_entry
    ["/#{entry}", "/admin#{entry}", "/stream/dock/state#{entry}", "/stream/dock?entry_token=", "/stream/dock?%",
     "/stream/dock?entry_token=#{'0' * 64}"].each { |path| assert_equal 401, @request.get(path).status, path }
    assert_equal 401, @request.get("/", "HTTP_COOKIE" => "staging_pass=#{key}").status

    ENV["STAGING_PASSWORD"] = "another-long-password"
    assert_equal 401, @request.get("/stream/dock#{entry}").status
    assert_equal 401, @request.get("/stream/dock", "HTTP_COOKIE" => "staging_stream=#{key}").status
  end

  test "an OBS left open keeps its entry: each question for news renews it" do
    answer = @request.get("/stream/live/state", "HTTP_COOKIE" => "staging_stream=#{Staging.stream_entry}")
    assert_match(/\Astaging_stream=#{Staging.stream_entry}; .*max-age=#{30.days.to_i}/i, answer.headers["set-cookie"])
  end

  test "off staging an address for OBS is the address alone" do
    ENV["GS_STAGING"] = nil
    assert_equal "https://x.test/stream/live", Staging.stream_address("https://x.test/stream/live")
  end
end
