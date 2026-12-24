# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    # cedhpt.com link, cedhpt.com's server side (owner, 2026-12-11).
    class CedhptLinksControllerTest < ActionDispatch::IntegrationTest
      NONCE = "e" * 64

      setup do
        @user = users(:player_one)
        CedhptLink.confirm!(user: @user, nonce: NONCE, name: "Bruno")
      end

      def claim(nonce = NONCE)
        post "/api/v1/cedhpt_links/claim", params: { nonce: nonce }, as: :json
      end

      test "claim answers the token and the player once, never cached, without a session" do
        claim

        assert_response :success
        assert_equal "no-store", response.headers["Cache-Control"]
        body = response.parsed_body
        assert_match CedhptLink::SECRET, body["token"]
        assert_equal({ "id" => @user.player.id, "name" => @user.name, "handle" => "player-one",
                       "profile_url" => "http://www.example.com/p/player-one" }, body["player"])
        assert_nil response.headers["Set-Cookie"]

        claim
        assert_response :not_found
      end

      test "an unknown or malformed nonce is 404" do
        claim("f" * 64)
        assert_response :not_found
        claim("short")
        assert_response :not_found
      end

      test "me answers the player's totals and events with the token, 401 without it" do
        claim
        token = response.parsed_body["token"]

        get "/api/v1/cedhpt_links/me", headers: { "Authorization" => "Bearer #{token}" }
        assert_response :success
        body = response.parsed_body
        assert_equal ["Player One", @user.player.id], body["player"].values_at("name", "id")
        assert_equal %w[conversion_rate events record top4 top_cuts win_rate wins], body["summary"].keys.sort
        assert_kind_of Array, body["events"]

        get "/api/v1/cedhpt_links/me", headers: { "Authorization" => "Bearer #{'0' * 64}" }
        assert_response :unauthorized
        get "/api/v1/cedhpt_links/me"
        assert_response :unauthorized
      end

      test "delete with the token unlinks and audits" do
        claim
        token = response.parsed_body["token"]

        delete "/api/v1/cedhpt_links/me", headers: { "Authorization" => "Bearer #{token}" }
        assert_response :no_content
        assert_nil @user.reload.cedhpt_link
        assert AuditEvent.exists?(action: "cedhpt_unlinked", subject_id: @user.id)

        get "/api/v1/cedhpt_links/me", headers: { "Authorization" => "Bearer #{token}" }
        assert_response :unauthorized
      end
    end
  end
end
