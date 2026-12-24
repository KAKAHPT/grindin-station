# frozen_string_literal: true

require "test_helper"

module StreamKit
  # Registering counts as agreeing to appear (owner, 2026-12-24): the registration box and the privacy page say so.
  class NoticeToPlayersTest < ActionDispatch::IntegrationTest
    include StreamKitTestHelper

    setup do
      @event = events(:medium_tournament_registration_open)
      @player = User.create!(name: "New Player", email_address: "new-player@example.com", password: "password123")
      post session_path, params: { session: { email_address: @player.email_address, password: "password123" } }
    end

    test "only where the organizer has the kit" do
      get play_event_path(@event.slug)
      assert_select "[data-registration]"
      assert_select "[data-may-be-streamed]", false
      stream_kit(@event.event_organizer)

      get play_event_path(@event.slug)
      assert_select "[data-may-be-streamed]", 1
    end

    test "the privacy page says what a stream shows, while the module is on" do
      get privacy_path
      assert_select "[data-privacy-streams]"
      Features.settings = Features.launch
      get privacy_path
      assert_select "[data-privacy-streams]", false
    ensure
      Features.settings = nil
    end
  end
end
