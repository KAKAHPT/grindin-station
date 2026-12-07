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

  # Owner, 2026-12-07: no line above the figures, the line under them across the whole card, and Follow in the card's
  # bottom right corner.
  test "on a phone the figures have one full-width line under them and Follow sits bottom right" do
    user = User.create!(name: "Northgate Gaming Lisboa", email_address: "org-#{SecureRandom.hex(3)}@example.com",
                        password: "password123", handle: "northgate-org")
    EventOrganizer.create!(user: user, description: "Monthly leagues.")
    use_phone_viewport(width: 375, height: 812)
    visit organizer_profile_path("northgate-org")
    assert_selector "[data-organizer-actions] a"

    box = page.evaluate_script(<<~JS)
      (() => {
        const card = document.querySelector("[data-organizer-header]").getBoundingClientRect();
        const stats = document.querySelector("[data-organizer-stats]");
        const line = stats.getBoundingClientRect();
        const follow = document.querySelector("[data-organizer-actions] a").getBoundingClientRect();
        const s = getComputedStyle(stats);
        return { top: s.borderTopWidth, full: Math.abs(line.left - card.left) <= 1.5 && Math.abs(line.right - card.right) <= 1.5,
                 right: card.right - follow.right, bottom: card.bottom - follow.bottom };
      })()
    JS
    assert_equal "0px", box["top"]
    assert box["full"], "the line under the figures does not cross the whole card"
    assert_in_delta 17, box["right"], 3
    assert_in_delta 17, box["bottom"], 3
  end
end
