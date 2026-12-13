# frozen_string_literal: true

require "test_helper"

module Play
  # Owner, 2026-12-13: once check-in opens, a player who has not checked in is asked at the top of the event's pages,
  # as soon as they open the event, with the Check in button right there.
  class CheckInPromptTest < ActionDispatch::IntegrationTest
    OPEN = Time.zone.local(2026, 11, 7, 11, 30)

    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                            state: :registration_open)
      @tournament.update!(start_time: Time.zone.local(2026, 11, 7, 14, 0), check_in_opens_hours_before: 3,
                          end_time: Time.zone.local(2026, 11, 7, 22, 0))
      @me = @tournament.event_participants.order(:created_at).first
      @me.player.user.update!(password: "password123")
      post session_path, params: { session: { email_address: @me.player.user.email_address, password: "password123" } }
    end

    test "inside the window every page of the event asks the player to check in, at the top" do
      travel_to OPEN do
        [play_event_path(@tournament.slug), play_pairings_path(@tournament.slug),
         play_standings_path(@tournament.slug)].each do |path|
          get path
          assert_response :success
          assert_select "[data-check-in-prompt]", 1, path
          assert_select "[data-check-in-prompt] form[action=?] button",
                        check_in_tournament_event_participants_path(@tournament), text: I18n.t("play.events.check_in")
        end
      end
    end

    test "the prompt sends the player to the event page checked in, and then it is gone" do
      travel_to OPEN do
        patch check_in_tournament_event_participants_path(@tournament)
        assert_redirected_to @tournament
        assert @me.reload.checked_in?

        get play_event_path(@tournament.slug)
        assert_select "[data-check-in-prompt]", count: 0
        assert_select "[data-you] [data-checked-in]", count: 1
      end
    end

    test "with a required decklist missing the prompt leads to the You card instead" do
      @tournament.update!(decklist_required: true)
      travel_to OPEN do
        get play_standings_path(@tournament.slug)
        assert_select "[data-check-in-prompt] form", count: 0
        assert_select "[data-check-in-prompt] a[data-check-in-prompt-deck][href=?]",
                      play_event_path(@tournament.slug, anchor: "you")
        get play_event_path(@tournament.slug)
        assert_select "section[data-you]#you"
      end
    end

    test "no prompt before the window, without self check-in, on the waiting list or for a visitor" do
      travel_to Time.zone.local(2026, 11, 7, 9, 0) do
        get play_event_path(@tournament.slug)
        assert_select "[data-check-in-prompt]", count: 0
      end
      travel_to OPEN do
        @tournament.update!(self_check_in_enabled: false)
        get play_event_path(@tournament.slug)
        assert_select "[data-check-in-prompt]", count: 0

        @tournament.update!(self_check_in_enabled: true)
        @me.update!(waitlisted: true, waitlist_position: 1)
        get play_event_path(@tournament.slug)
        assert_select "[data-check-in-prompt]", count: 0

        delete session_path
        get play_event_path(@tournament.slug)
        assert_select "[data-check-in-prompt]", count: 0
      end
    end
  end
end
