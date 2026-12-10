# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode → My Subscription (owner, 2026-12-10): under Settings, for organizers; a short text for now, the
  # plans come later. Players never pay (organizer tiers only).
  class SubscriptionControllerTest < ActionDispatch::IntegrationTest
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
