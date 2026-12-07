# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a phone the organizer's name sits under the logo on one line (long names no longer wrap
# beside it), the @handle sits right beside the logo, and the description is plain white.
class OrganizerHeaderPhoneTest < ApplicationSystemTestCase
  test "on a phone the name is under the logo on one line and the handle beside the logo" do
    user = User.create!(name: "Northgate Gaming Lisboa", email_address: "org-#{SecureRandom.hex(3)}@example.com",
                        password: "password123", handle: "northgate-org")
    EventOrganizer.create!(user: user, description: "Monthly leagues.")
    use_phone_viewport(width: 375, height: 812)
    visit organizer_profile_path("northgate-org")
    assert_selector "[data-organizer-player]"

    box = page.evaluate_script(<<~JS)
      (() => {
        const rect = (sel) => document.querySelector(sel).getBoundingClientRect();
        const logo = rect("[data-organizer-header] .org-ph-avatar");
        const h1 = document.querySelector("[data-organizer-header] h1");
        const name = h1.getBoundingClientRect();
        const handle = rect("[data-organizer-player]");
        const lineHeight = parseFloat(getComputedStyle(h1).lineHeight);
        return { below: name.top >= logo.bottom, oneLine: name.height < lineHeight * 1.5,
                 beside: handle.left >= logo.right && handle.left - logo.right < 30,
                 level: handle.top >= logo.top && handle.bottom <= logo.bottom,
                 text: getComputedStyle(document.querySelector("[data-organizer-description]")).color };
      })()
    JS
    assert box["below"], "the name is not under the logo"
    assert box["oneLine"], "the name wraps"
    assert box["beside"], "the handle is not right beside the logo"
    assert box["level"], "the handle is not level with the logo"
    assert_equal "rgb(255, 255, 255)", box["text"]
  end
end
