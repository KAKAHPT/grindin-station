# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode → My Subscription (2026-12-10): under Settings, for organizers; the plans come later. It holds the
  # extras (the Stream Kit) and the organizer guide. Players never pay (organizer tiers only).
  class SubscriptionControllerTest < ActionDispatch::IntegrationTest
    teardown { Features.settings = nil }

    def sign_in(user)
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    test "an organizer finds My Subscription under Settings and a page for the plans to come" do
      sign_in users(:organizer_user)

      get organizer_root_path
      lines = css_select("[data-organizer-sidebar] [data-sidebar-line]").pluck("data-sidebar-line")
      assert_equal %w[settings subscription], lines.last(2)

      get organizer_subscription_path

      assert_response :success
      assert_select "h1", "My Subscription"
      assert_select "[data-subscription-plans]", text: /Plans are coming soon/
    end

    test "the Stream Kit is an extra with its page behind Open" do
      sign_in users(:organizer_user)

      get organizer_subscription_path

      assert_select "[data-subscription-extra=stream_kit]", 1 do
        assert_select "b", "Stream Kit"
        assert_select "span", "To stream your event live"
        assert_select "a[href=?][aria-label='Open: Stream Kit']", organizer_stream_kit_path, text: "Open"
      end
    end

    test "until the kit is out its line says so, and with the module off there are no extras" do
      sign_in users(:organizer_user)

      Features.settings = Features.settings.merge(stream_kit_open: false)
      get organizer_subscription_path
      assert_select "[data-subscription-extra=stream_kit] span", I18n.t("stream_kit.site.soon")
      assert_select "[data-subscription-extra=stream_kit] a[href=?]", organizer_stream_kit_path

      Features.settings = Features.settings.merge(stream_kit: false)
      get organizer_subscription_path
      assert_response :success
      assert_select "[data-subscription-extra]", 0
      assert_select "h3", 0
      assert_select "[data-subscription-guide]", 1
    end

    test "staff without an organizer account see no My Subscription" do
      judge = users(:player_one)
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      EventStaff.create!(event: event, user: judge, role: "judge")
      sign_in judge

      get organizer_root_path
      assert_select "[data-sidebar-line=subscription]", count: 0

      get organizer_subscription_path
      assert_redirected_to organizer_root_url
    end
  end
end
