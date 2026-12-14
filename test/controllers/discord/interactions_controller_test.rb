# frozen_string_literal: true

require "test_helper"

# Discord signs every interaction (Ed25519 over timestamp + body); anything not signed by the application's key,
# or older than five minutes, is refused before it is read.
class DiscordInteractionsControllerTest < ActionDispatch::IntegrationTest
  include DiscordSigning

  test "a signed PING is answered with a PONG" do
    with_discord { post_interaction({ type: 1 }) }

    assert_response :success
    assert_equal({ "type" => 1 }, response.parsed_body)
  end

  test "a wrong, missing or other key's signature is refused" do
    with_discord do
      body = { type: 1 }.to_json
      post discord_interactions_path, params: body, headers: { "Content-Type" => "application/json" }
      assert_response :unauthorized

      post discord_interactions_path, params: body,
                                      headers: discord_headers(body, key: OpenSSL::PKey.generate_key("ED25519"))
      assert_response :unauthorized

      headers = discord_headers(body).merge("X-Signature-Ed25519" => "zz")
      post discord_interactions_path, params: body, headers: headers
      assert_response :unauthorized

      post discord_interactions_path, params: { type: 2 }.to_json, headers: discord_headers(body)
      assert_response :unauthorized
    end
  end

  test "an interaction older than five minutes is refused" do
    with_discord { post_interaction({ type: 1 }, timestamp: 6.minutes.ago.to_i.to_s) }

    assert_response :unauthorized
  end

  test "without the bot's keys the address is not found" do
    with_env("DISCORD_PUBLIC_KEY" => nil, "DISCORD_BOT_TOKEN" => nil) do
      post discord_interactions_path, params: "{}", headers: { "Content-Type" => "application/json" }
    end

    assert_response :not_found
  end

  test "with the module off the address is not found" do
    Features.settings = Features.settings.merge(discord: false)
    with_discord { post_interaction({ type: 1 }) }

    assert_response :not_found
  ensure
    Features.settings = nil
  end
end
