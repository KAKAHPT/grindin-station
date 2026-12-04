# frozen_string_literal: true

require "test_helper"

# The Organizer mode button always opens the dashboard (its left menu leads on), from any public page, an event the
# viewer works included, and from inside Organizer mode: it never jumps between an event's public and organizer pages.
class OrganizerModeButtonTest < ActionDispatch::IntegrationTest
  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  # The user menu's Organizer mode line on the page just fetched (after its redirect, if any) leads to path.
  def assert_organizer_mode_leads_to(path, _page = nil)
    follow_redirect! while response.redirect?
    assert_select "a[data-organizer-mode][href=?]", path
  end

  # Open for registration, so its public page shows to anyone signed in.
  setup { @tournament = events(:medium_tournament_registration_open) }

  test "from a page with no event, it opens the dashboard" do
    sign_in users(:organizer_user)

    [root_path, circuits_path, events_path].each do |page|
      get page
      assert_organizer_mode_leads_to organizer_root_path, page
    end
  end

  # /organizers starts with the same letters as /organizer, and is still a public page.
  test "from the organizers list, it opens the dashboard" do
    sign_in users(:organizer_user)

    get organizers_path

    assert_organizer_mode_leads_to organizer_root_path
    assert_select "a[data-organizer-mode].on", count: 0
  end

  test "from the page of an event the viewer organizes, it opens the dashboard" do
    sign_in users(:organizer_user)

    [tournament_path(@tournament), play_event_path(@tournament.slug)].each do |page|
      get page
      assert_organizer_mode_leads_to organizer_root_path, page
    end
  end

  test "a league page opens the dashboard, and so does the league's organizer page" do
    sign_in users(:organizer_user)
    league = leagues(:standard_league)

    get league_path(league)
    assert_organizer_mode_leads_to organizer_root_path

    get organizer_league_path(league)
    assert_response :success
    assert_organizer_mode_leads_to organizer_root_path
    assert_select "a[data-organizer-mode].on"
  end

  test "staff on the event get the dashboard too" do
    judge = User.create!(name: "Floor Judge", email_address: "judge@example.com", password: "password123")
    EventStaff.create!(event: @tournament, user: judge, role: "judge")
    sign_in judge

    get tournament_path(@tournament)

    assert_organizer_mode_leads_to organizer_root_path
  end

  test "from another organizer's event, it opens the dashboard, never a page that refuses them" do
    other = User.create!(name: "Other Organizer", email_address: "other-org@example.com", password: "password123")
    other.initialize_organizer
    sign_in other

    get tournament_path(@tournament)

    assert_organizer_mode_leads_to organizer_root_path
  end
end
