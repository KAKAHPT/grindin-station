# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05: the name block under the profile cover two tones lighter (option 2 of 2), no longer near black,
# and the cover's fade ends in that same grey so cover and name block still meet without a line.
class ProfileHeadToneTest < ApplicationSystemTestCase
  test "the profile's name block is a dark grey, not near black, and the cover fades into it" do
    user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    user.banner.attach(io: file_fixture("cover2.jpg").open, filename: "cover2.jpg", content_type: "image/jpeg")
    use_phone_viewport
    visit profile_path("rita")

    look = page.evaluate_script(<<~JS)
      (() => ({
        head: getComputedStyle(document.querySelector(".pf-head")).backgroundImage,
        fade: getComputedStyle(document.querySelector(".pf-banner"), "::after").backgroundImage
      }))()
    JS
    assert_match(/\Alinear-gradient\(rgb\(42, 46, 52\)/, look["head"])
    assert_includes look["fade"], "rgba(42, 46, 52, 0.95)"
  end
end
