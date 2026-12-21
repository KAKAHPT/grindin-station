# frozen_string_literal: true

require "test_helper"

# Owner on a phone, 2026-12-21: a player who picked pronouns on their account sees them on their public profile,
# beside the name, in the page's language; also when the results are kept private.
class ProfilePronounsTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita-pron@example.com",
                         password: "password123", pronouns: "she_her")
  end

  test "the picked pronouns show beside the name" do
    get profile_path("rita")

    assert_select "[data-profile-pronouns]", text: "she/her"
  end

  test "in the page's language, also with the results private" do
    @user.update!(show_results: false)
    get profile_path("rita", locale: "pt")

    assert_select "[data-profile-pronouns]", text: "ela/dela"
  end

  test "nothing when none was picked" do
    @user.update!(pronouns: nil)
    get profile_path("rita")

    assert_select "[data-profile-pronouns]", count: 0
  end
end
