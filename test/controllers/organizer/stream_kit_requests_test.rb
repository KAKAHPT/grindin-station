# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode → Stream Kit without the kit: the button that asks for it (2026-12-24).
  class StreamKitRequestsTest < ActionDispatch::IntegrationTest
    include StreamKitTestHelper

    setup do
      @owner = users(:organizer_user).tap { |user| user.update!(password: "password123") }
      post session_path, params: { session: { email_address: @owner.email_address, password: "password123" } }
    end

    teardown { Features.settings = nil }

    test "until the kit is out everybody reads that it comes soon, and nobody can ask, given one or not" do
      Features.settings = Features.settings.merge(stream_kit_open: false)
      [false, true].each do |given|
        stream_kit(@owner.event_organizer) if given
        get organizer_stream_kit_path

        assert_select "[data-stream-kit-soon]", text: I18n.t("stream_kit.site.soon"), count: 1
        assert_select "[data-stream-kit-none] form", count: 0
        assert_select "[data-sidebar-line=subscription][aria-current=page]"
        post ask_organizer_stream_kit_path
        assert_response :not_found
      end
      assert_nil @owner.event_organizer.reload.stream_kit_asked_at
    end

    test "without a kit: ask once, wait for the answer, and after a not now ask again in 30 days" do
      admins = User.where(admin: true).ids
      get organizer_stream_kit_path
      assert_select "form[action='#{ask_organizer_stream_kit_path}'] button"
      assert_select "video[data-home-film=stream_kit][muted]"
      2.times { post ask_organizer_stream_kit_path }
      assert_redirected_to organizer_stream_kit_path
      assert_equal admins.sort, Notification.where(kind: "stream_kit_asked").pluck(:user_id).sort
      %w[en pt es].each do |locale|
        get organizer_stream_kit_path(locale: locale)
        assert_select "[data-stream-kit-asked]"
        assert_select "form[action*='/ask']", false
        assert_no_match(/translation[ _]missing/i, response.body)
      end

      organizer = @owner.event_organizer
      assert StreamKit::Request.new(organizer.reload).decline!
      post ask_organizer_stream_kit_path
      assert_nil organizer.reload.stream_kit_asked_at
      %w[en pt es].each do |locale|
        get organizer_stream_kit_path(locale: locale)
        assert_select "[data-stream-kit-declined]"
        assert_no_match(/translation[ _]missing/i, response.body)
      end
      organizer.update!(stream_kit_declined_at: 30.days.ago.end_of_day)
      post ask_organizer_stream_kit_path
      assert organizer.reload.stream_kit_asked_at
    end

    test "with the kit there is nothing to ask" do
      kit = stream_kit
      post ask_organizer_stream_kit_path
      assert_nil @owner.event_organizer.reload.stream_kit_asked_at
      kit.update!(ends_on: Date.yesterday)
      get organizer_stream_kit_path
      assert_select "form[action='#{ask_organizer_stream_kit_path}']"
    end
  end
end
