# frozen_string_literal: true

require "application_system_test_case"

# The page beside the event forms follows what is typed in place: loaded again at each change it went blank for a
# moment and back to its top.
class LivePreviewInPlaceTest < ApplicationSystemTestCase
  setup do
    page.current_window.resize_to(1440, 900)
    sign_in_as(users(:organizer_user))
  end

  test "typing in a new tournament changes the preview without loading it again" do
    visit new_organizer_tournament_path
    assert_follows_in_place(field: "tournament[name]", section: "[data-about]")
  end

  test "typing in a new league changes the preview without loading it again" do
    visit new_organizer_league_path
    assert_follows_in_place(field: "league[name]", section: "[data-about]")
  end

  test "the settings of a tournament change their preview without loading it again" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    visit edit_organizer_tournament_path(tournament)
    assert_follows_in_place(field: "tournament[name]", section: "[data-about]")
  end

  private

  # The very same page stays in the frame (what is written on its window is still there), where it was scrolled to.
  def assert_follows_in_place(field:, section:)
    in_preview do
      assert_selector section
      sleep 0.1 until preview_ready?
      page.execute_script("window.__same = true; window.scrollTo(0, 150)")
    end
    fill_in field, with: "Harbour Cup"
    assert_preview_shows "Harbour Cup"
    fill_in field, with: "Harbour Cup II"
    assert_preview_shows "Harbour Cup II"
  end

  def assert_preview_shows(name)
    in_preview do
      assert_selector "[data-event-header] h1", text: name
      assert page.evaluate_script("window.__same === true"), "the preview was loaded again"
      # A longer name makes the banner taller, and the browser keeps what is being read in its place.
      assert_in_delta 150, page.evaluate_script("window.scrollY"), 60, "the preview went back to its top"
    end
  end

  def preview_ready? = page.evaluate_script("document.readyState === 'complete' && !!window.Turbo")

  def in_preview(&block) = within_frame(find("[data-live-preview-pane] iframe"), &block)
end
