# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a player's profile the grey text is much lighter (near white), and Follow is a white button
# with dark text as on the rest of the site, on phones and computers alike.
class ProfileColoursTest < ApplicationSystemTestCase
  setup do
    User.create!(name: "Nora Bennett", email_address: "nora-#{SecureRandom.hex(3)}@example.com",
                 password: "password123", handle: "nora-colours", country: "ES")
  end

  test "the grey text is much lighter and Follow is white on a computer and on a phone" do
    [nil, [375, 812]].each do |size|
      use_phone_viewport(width: size[0], height: size[1]) if size
      visit profile_path("nora-colours")
      assert_selector "[data-profile-country]"
      look = page.evaluate_script(<<~JS)
        (() => {
          const follow = getComputedStyle(document.querySelector("[data-profile-follow] [data-follow]"));
          return { grey: getComputedStyle(document.querySelector("[data-profile-country]")).color,
                   back: follow.backgroundColor, text: follow.color };
        })()
      JS
      assert_equal "rgb(221, 225, 230)", look["grey"], "grey text at #{size.inspect}"
      assert_equal "rgb(238, 240, 242)", look["back"], "Follow background at #{size.inspect}"
      assert_equal "rgb(31, 35, 40)", look["text"], "Follow text at #{size.inspect}"
    end
  end
end
