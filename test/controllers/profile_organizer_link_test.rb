# frozen_string_literal: true

require "test_helper"

# A player who also organizes: their player profile leads to their organizer page (and that page back to the profile).
class ProfileOrganizerLinkTest < ActionDispatch::IntegrationTest
  teardown { Features.settings = nil }

  test "an organizer's player profile links to their organizer page" do
    get profile_path("organizer-user")

    assert_response :success
    assert_select "a[data-profile-organizer][href=?]", organizer_profile_path("organizer-user")
  end

  test "the organizer page links back to the player profile" do
    get organizer_profile_path("organizer-user")

    assert_select "a[data-organizer-player][href=?]", profile_path("organizer-user")
  end

  test "a player who does not organize has no organizer link" do
    get profile_path(users(:player_one).handle)

    assert_response :success
    assert_select "a[data-profile-organizer]", count: 0
  end

  test "no link while the organizers module is paused (its pages answer not found)" do
    Features.settings = Features::NAMES.index_with(true).merge(organizers: false)

    get profile_path("organizer-user")

    assert_select "a[data-profile-organizer]", count: 0
  end

  test "no link to a suspended organizer's page" do
    users(:organizer_user).event_organizer.update!(suspended_at: Time.current)

    get profile_path("organizer-user")

    assert_select "a[data-profile-organizer]", count: 0
  end
end
