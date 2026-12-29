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

  test "a picture that is too big takes the earlier choice off the page too, since nothing is sent" do
    big = Rails.root.join("tmp/too-big-avatar.jpg").tap { |path| File.binwrite(path, "x" * 3.megabytes) }
    user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    sign_in_as(user)
    visit account_path
    attach_file "user[avatar]", file_fixture("cover1.jpg"), make_visible: true
    assert_selector "img[data-image-preview-target='image'][src^='blob:']"

    attach_file "user[avatar]", big, make_visible: true
    within("[data-file-too-big][open]") { click_button "OK" }
    assert_selector "[data-image-preview-target='placeholder']", text: "R"
    assert_no_selector "img[data-image-preview-target='image']"
  end
end
