# frozen_string_literal: true

require "application_system_test_case"

# The account page (where a player edits the profile) on the event page's greys (owner, 2026-12-05): every box a step
# lighter than the page, and the fields, the file pickers included, a clearly lighter grey.
class AccountSoftBoxesTest < ApplicationSystemTestCase
  include SeenColour

  test "the account boxes and their fields use the lighter event-page greys" do
    user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    sign_in_as(user)
    visit account_path
    assert_selector "[data-account] section.card", minimum: 3

    count = page.evaluate_script(<<~JS)
      (() => {
        const boxes = document.querySelectorAll("[data-account] section.card");
        boxes.forEach((box, i) => { box.dataset.box = i; });
        return boxes.length;
      })()
    JS
    count.times { |i| assert_operator seen("[data-box='#{i}'] > div"), :>=, 170, "box #{i + 1} is lighter" }
    assert_operator seen("[data-account] #user_name"), :>=, 290, "a text field is a clearly lighter grey"
    assert_operator seen("[data-account] .file-field"), :>=, 290, "the avatar picker too"
  end
end
