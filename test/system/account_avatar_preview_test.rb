# frozen_string_literal: true

require "application_system_test_case"

# The account page shows a chosen avatar at once, before "Save": the initial gives way to the local picture.
class AccountAvatarPreviewTest < ApplicationSystemTestCase
  test "choosing an avatar shows it before the form is saved" do
    user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    sign_in_as(user)
    visit account_path

    assert_selector "[data-image-preview-target='placeholder']", text: "R"
    attach_file "user[avatar]", file_fixture("cover1.jpg"), make_visible: true

    assert_selector "img[data-image-preview-target='image'][src^='blob:']"
    assert_no_selector "[data-image-preview-target='placeholder']"
    assert_not user.reload.avatar.attached?
  end
end
