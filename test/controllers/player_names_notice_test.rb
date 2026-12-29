# frozen_string_literal: true

require "test_helper"

# An event may show a player's Discord username (2026-12-22): the privacy page and the account say so, only
# while Discord sign-in is set up.
class PlayerNamesNoticeTest < ActionDispatch::IntegrationTest
  include EnvHelper

  test "with Discord sign-in the privacy page and the account say an event may show the Discord name" do
    with_env("DISCORD_CLIENT_ID" => "id") do
      get privacy_path
      assert_select "[data-privacy-discord-names]", text: /Discord username/

      post session_path,
           params: { session: { email_address: users(:player_one).email_address, password: "password123" } }
      get account_path(section: "links")
      assert_select "[data-discord-names-hint]", text: /Discord username/
    end
  end

  test "without Discord sign-in neither says it" do
    get privacy_path
    assert_select "[data-privacy-discord-names]", count: 0
    post session_path, params: { session: { email_address: users(:player_one).email_address, password: "password123" } }
    get account_path(section: "links")
    assert_select "[data-discord-names-hint]", count: 0
  end
end
