# frozen_string_literal: true

require "test_helper"

module Organizer
  class StreamKitsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include StreamKitTestHelper

    setup do
      Features.settings = Features.settings.dup # the tests' set, also while one of them is the test site
      @owner = users(:organizer_user).tap { |user| user.update!(password: "password123") }
      @tournament = streamed_tournament
      post session_path, params: { session: { email_address: @owner.email_address, password: "password123" } }
    end

    teardown { Features.settings = nil }

    test "without a kit the page says how to have one and nothing else answers" do
      get organizer_stream_kit_path
      assert_select "[data-stream-kit-none]"
      get scenes_organizer_stream_kit_path("mac")
      assert_response :not_found
    end

    test "the page in three languages, with the scene file of each system" do
      kit = stream_kit
      %w[en pt es].each do |locale|
        get organizer_stream_kit_path(locale: locale)
        assert_response :success
        assert_select "a[data-scene-file]", 2
        assert_select "a[data-stream-kit-guide]" do |link|
          assert Rails.public_path.join(link.first["href"].delete_prefix("/")).file?, "the #{locale} guide is shipped"
        end
        assert_no_match(/translation[ _]missing/i, response.body)
      end
      %w[mac windows].each do |system|
        get scenes_organizer_stream_kit_path(system)
        assert_includes response.body, "/stream/live#t=#{kit.overlay_token}"
      end
      get scenes_organizer_stream_kit_path("linux")
      assert_response :not_found
    end

    test "on the test site the scene file and the dock's address carry the entry OBS needs, before the kit's key" do
      kit = stream_kit
      env = { "GS_STAGING" => "1", "STAGING_PASSWORD" => "correct-horse-staple" }
      before = env.keys.index_with { |key| ENV.fetch(key, nil) }
      env.each { |key, value| ENV[key] = value }
      cookies["staging_pass"] = Staging.pass
      entry = "?entry_token=#{Staging.stream_entry}"

      get scenes_organizer_stream_kit_path("mac")
      assert_includes response.body, "/stream/live#{entry}#t=#{kit.overlay_token}"
      assert_includes response.body, "/stream/live/caster#{entry}#t=#{kit.overlay_token}&n=1"
      get organizer_stream_kit_path
      assert_select "code.sk-address", text: %r{/stream/dock\?entry_token=\h{64}\z}
    ensure
      before&.each { |key, value| ENV[key] = value }
    end

    test "the brand for all events, then one event keeps only what it changes" do
      kit = stream_kit
      patch organizer_stream_kit_path,
            params: { brand: { name: "Lisbon Open", colour: "#F07A4A", show_flags: "0", language: "pt" } }
      patch organizer_stream_kit_path(event: @tournament.id),
            params: { brand: { name: "Lisbon Open", colour: "#7fa8ff", show_flags: "0", language: "pt" } }

      row = kit.brands.find_by(event: @tournament)
      assert_equal [nil, "#7fa8ff", nil, nil], row.values_at(:name, :colour, :show_flags, :language)
      patch organizer_stream_kit_path, params: { brand: { name: "Porto Open", show_flags: "1" } }
      look = kit.reload.brand_for(@tournament)
      assert_equal ["Porto Open", "#7fa8ff", true], [look.name, look.colour, look.show?("flags")]
    end

    test "a wrong colour and a file that is no picture are refused with words" do
      stream_kit
      patch organizer_stream_kit_path, params: { brand: { colour: "red" } }
      assert_response :unprocessable_content
      assert_select "[role=alert]"
      assert_no_match(/translation missing/i, response.body)

      file = Rack::Test::UploadedFile.new(StringIO.new("<svg onload=alert(1)>"), "image/svg+xml",
                                          original_filename: "x.svg")
      patch organizer_stream_kit_path, params: { brand: { logo: file } }
      assert_response :unprocessable_content
      assert_no_match(/translation missing/i, response.body)
      assert_not ActiveStorage::Attachment.exists?(record_type: "StreamKit::Brand")
    end

    test "sponsors up to the limit" do
      kit = stream_kit
      7.times { |number| post sponsors_organizer_stream_kit_path, params: { sponsor: { name: "Shop #{number}" } } }
      assert_equal 6, kit.sponsors.count
      assert_equal "There is room for 6 sponsors", flash[:alert]
      delete sponsor_organizer_stream_kit_path(kit.sponsors.first)
      assert_equal 5, kit.sponsors.count
    end

    test "a new link ends the old one, and Disconnect ends a dock" do
      kit = stream_kit
      old = kit.overlay_token
      post new_link_organizer_stream_kit_path
      assert_nil StreamKit::Kit.for_overlay(old)

      dock, token = StreamKit::Dock.open!(user: @owner)
      delete dock_organizer_stream_kit_path(dock)
      assert_nil StreamKit::Dock.for_token(token)
    end

    test "another person's dock, sponsor and event are not reachable" do
      stream_kit
      stranger = User.create!(name: "Other", email_address: "other-kit@example.com", password: "password123")
      other = stream_kit(EventOrganizer.create!(user: stranger))
      dock, = StreamKit::Dock.open!(user: stranger)
      sponsor = other.sponsors.create!(name: "Theirs")

      delete dock_organizer_stream_kit_path(dock)
      assert_response :not_found
      delete sponsor_organizer_stream_kit_path(sponsor)
      assert_response :not_found
      assert StreamKit::Dock.exists?(dock.id) && StreamKit::Sponsor.exists?(sponsor.id)
    end

    test "the previews are this site's own frames" do
      stream_kit
      StreamKit::Preview::SCREENS.each_key do |screen|
        get preview_organizer_stream_kit_path(screen)
        assert_response :success
        assert_match(/frame-ancestors 'self'/, response.headers["Content-Security-Policy"])
      end
      get preview_organizer_stream_kit_path("nothing")
      assert_response :not_found
    end
  end
end
