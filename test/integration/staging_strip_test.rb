# frozen_string_literal: true

require "test_helper"

# The "test site" strip (lib/staging.rb): on every page of staging, never on the real site.
class StagingStripTest < ActionDispatch::IntegrationTest
  PASSWORD = "correct-horse-staple"

  setup { @previous = %w[GS_STAGING STAGING_PASSWORD].index_with { |key| ENV.fetch(key, nil) } }
  teardown { @previous.each { |key, value| ENV[key] = value } }

  def on_staging!
    ENV["GS_STAGING"] = "1"
    ENV["STAGING_PASSWORD"] = PASSWORD
  end

  def gate
    { "HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic.encode_credentials(Staging::USER, PASSWORD) }
  end

  test "staging pages carry the strip" do
    on_staging!
    [root_path, new_session_path, new_registration_path].each do |path|
      get path, headers: gate
      assert_response :success
      assert_select "[data-staging-strip]", text: /TEST SITE/, count: 1
    end
  end

  test "the real site has no strip" do
    ENV["GS_STAGING"] = nil
    get root_path
    assert_select "[data-staging-strip]", count: 0
  end
end
