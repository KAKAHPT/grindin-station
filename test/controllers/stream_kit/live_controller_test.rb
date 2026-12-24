# frozen_string_literal: true

require "test_helper"

module StreamKit
  class LiveControllerTest < ActionDispatch::IntegrationTest
    include StreamKitTestHelper

    setup do
      @kit = stream_kit(event: streamed_tournament)
      @token = @kit.overlay_token
    end

    def ask(path, token: @token, **params)
      get(path, params: params, headers: { "Authorization" => "Bearer #{token}" })
    end

    def ping(**params)
      post(stream_live_ping_path, params: params, as: :json, headers: { "Authorization" => "Bearer #{@token}" })
    end

    test "only with the kit's link, until a new one is made" do
      ask(stream_live_state_path)
      assert_response :success
      assert_match(/no-store/, response.headers["Cache-Control"])

      ask(stream_live_state_path, token: "#{@token}x")
      assert_response :unauthorized
      @kit.new_link!
      ask(stream_live_state_path)
      assert_response :unauthorized
    end

    test "a kit taken away stops; one whose time ends goes on to the end of the event" do
      @kit.update!(ends_on: Date.yesterday)
      ask(stream_live_state_path)
      assert_response :success
      @kit.update!(revoked_at: Time.current)
      ask(stream_live_state_path)
      assert_response :gone
    end

    test "the page sets no cookie and may be asked by OBS without an account" do
      get stream_live_path

      assert_response :success
      assert_nil response.headers["Set-Cookie"]
      assert_select "meta[name=robots][content*=noindex]"
    end

    test "a scene changed by hand in OBS is followed; a report from before the last order is not" do
      command(@kit, "take", number: 1)
      seq = Stage.of(@kit)["seq"]
      ping(scene: Scenes::ALL.find { |scene| scene.screen == "standings" }.name, seq: seq - 1)
      assert_equal "table", Stage.of(@kit.reload)["screen"]
      ping(scene: Scenes::ALL.find { |scene| scene.screen == "standings" }.name, seq: seq, level: 4, version: "33.0.1")

      assert_equal "standings", Stage.of(@kit.reload)["screen"]
      assert_predicate @kit, :obs_on?
    end

    test "a caster's address is given only while that caster is at home" do
      ask(stream_live_caster_link_path, number: 1)
      assert_nil json["url"]
      command(@kit, "casters", casters: [{ name: "Ana", source: "remote" }])
      ask(stream_live_caster_link_path, number: 1)

      assert_match %r{\Ahttps://vdo\.ninja/\?view=gs}, json["url"]
      ask(stream_live_caster_link_path, number: 99)
      assert_nil json["url"]
    end

    test "only the caster's page may show VDO.Ninja" do
      get stream_live_caster_path
      assert_match(%r{frame-src https://vdo\.ninja}, response.headers["Content-Security-Policy"])
      get stream_live_path
      assert_no_match(/vdo\.ninja/, response.headers["Content-Security-Policy"])
    end
  end
end
