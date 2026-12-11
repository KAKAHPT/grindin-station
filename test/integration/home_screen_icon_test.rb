# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-11: saved to an iPhone's home screen, the real site still showed the logo of before 2026-11-26.
# No page named the icon, so the phone asked for /apple-touch-icon.png, which is served with a one-year cache, and
# kept its old copy. Every page names the icon with a version taken from the file, so a new picture is a new address.
class HomeScreenIconTest < ActionDispatch::IntegrationTest
  test "every layout names the home screen icon with the file's version" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    version = Digest::SHA256.file(Rails.public_path.join("apple-touch-icon.png")).hexdigest.first(8)

    [root_path, events_path, play_event_path(tournament.slug), new_session_path].each do |path|
      get path
      assert_select "link[rel='apple-touch-icon'][href=?]", "/apple-touch-icon.png?v=#{version}", { count: 1 }, path
    end
  end

  test "the versioned address serves the icon" do
    get "/apple-touch-icon.png?v=anything"
    assert_response :success
    assert_equal "image/png", response.media_type
  end
end
