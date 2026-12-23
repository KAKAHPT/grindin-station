# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-06: no sentence mentions Discord while Discord sign-in is not set up (OmniauthHelper#oauth_t).
class OauthCopyTest < ActionDispatch::IntegrationTest
  test "without Discord sign-in the pages name only Google" do
    [new_session_path, new_registration_path, new_password_path, privacy_path].each do |path|
      get path
      assert_no_match(/or Discord|and Discord|with Discord/, response.body, path)
    end
    assert_select "h3", text: "Sign in with Google"
  end

  test "with Discord sign-in set up the pages name both" do
    ENV["DISCORD_CLIENT_ID"] = "id"
    get new_session_path
    assert_select "[data-oauth-opens-account]", text: /With Google or Discord your account is created at once/
    get privacy_path
    assert_select "h3", text: "Sign in with Google or Discord"
  ensure
    ENV.delete("DISCORD_CLIENT_ID")
  end
end
