# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-09, in Chrome: the staff's decklist window (Judge Center, roster) on a darker background.
class StaffDecklistWindowTest < ApplicationSystemTestCase
  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @entry = @tournament.event_participants.first
    @entry.update!(deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 1.day.ago,
                   decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg")
    @judge = User.create!(name: "Judge", email_address: "judge-#{SecureRandom.hex(3)}@example.com",
                          password: "password123", confirmed_at: Time.current)
    EventStaff.create!(event: @tournament, user: @judge, role: "judge")
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  test "the decklist window has a dark background" do
    sign_in_as @judge
    visit organizer_tournament_decklist_path(@tournament, @entry)
    assert_selector "[data-deck-list]"
    background = page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-modal-body]:has([data-deck-list])')).backgroundColor"
    )
    assert_equal "rgb(36, 40, 45)", background
  end
end
