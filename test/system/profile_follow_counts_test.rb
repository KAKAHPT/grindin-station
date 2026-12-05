# frozen_string_literal: true

require "application_system_test_case"

# The follower counts sit in the profile header's bottom-right corner, on the Organizer page row (owner, 2026-12-05).
class ProfileFollowCountsTest < ApplicationSystemTestCase
  ALIGNMENT = <<~JS
    (() => {
      const head = document.querySelector(".pf-head").getBoundingClientRect();
      const counts = document.querySelector("[data-profile-foot] [data-follow-counts]").getBoundingClientRect();
      const link = document.querySelector("[data-profile-organizer]").getBoundingClientRect();
      const middle = (r) => r.top + r.height / 2;
      return [Math.round(head.right - 20 - counts.right), Math.round(middle(counts) - middle(link))];
    })()
  JS

  # The phone is emulated (use_phone_viewport, undone after the test); resizing the window itself would leave
  # later tests in the same browser at phone width.
  [1280, 390].each do |width|
    test "at #{width} px the counts are on the Organizer page row, at the header's right edge" do
      use_phone_viewport(width: width) if width < 500
      visit profile_path(users(:organizer_user).handle)

      assert_selector "[data-profile-foot] [data-follow-counts]", text: /followers?/
      assert_equal [0, 0], page.evaluate_script(ALIGNMENT)
    end
  end
end
