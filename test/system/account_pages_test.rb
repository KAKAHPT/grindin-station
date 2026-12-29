# frozen_string_literal: true

require "application_system_test_case"

# The account's pages on every screen: no box round them, dark glass fields with white letters, nothing past the
# screen's edge; the menu at the left on a computer, one button on a phone.
class AccountPagesTest < ApplicationSystemTestCase
  FIELD = "rgba(255, 255, 255, 0.06)"
  WHITE = "rgb(255, 255, 255)"
  SECTIONS = [nil, "visibility", "links", "password", "team", "judge", "delete"].freeze
  SIZES = { 1440 => 900, 1024 => 768, 844 => 390, 640 => 900, 390 => 844, 320 => 568 }.freeze
  # What sticks out of the screen, or of the page's own column.
  OUT = <<~JS
    [...document.querySelectorAll(".ac *")].filter((el) => {
      const box = el.getBoundingClientRect();
      return box.width > 1 && !el.closest("dialog") && (box.left < -0.5 || box.right > innerWidth + 0.5);
    }).map((el) => el.outerHTML.slice(0, 90))
  JS

  setup do
    @user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    sign_in_as(@user)
  end

  %w[en pt es].each do |locale|
    test "every page fits every screen, in #{locale}" do
      SECTIONS.each do |section|
        SIZES.each do |width, height|
          use_phone_viewport(width: width, height: height)
          visit account_path(section: section, locale: locale)
          assert_equal [], page.evaluate_script(OUT), "#{section} #{width}"
          assert_equal width >= 640, page.has_css?(".ac-side", wait: 0), "menu at the left: #{width}"
          assert_equal width < 640, page.has_css?("[data-tabs-drawer]", wait: 0), "menu button: #{width}"
        end
      end
    end
  end

  test "no box, and dark glass fields" do
    [nil, "visibility", "password", "delete"].each do |section|
      visit account_path(section: section)
      assert_equal "rgba(0, 0, 0, 0)", style(".ac-page", "backgroundColor")
      assert_equal FIELD, style(".ac-page .field-input", "backgroundColor")
      assert_equal WHITE, style(".ac-page .field-input", "color")
      assert_equal WHITE, style(".ac-page .field label", "color")
    end
    visit account_path
    assert_not_equal "none", style("#user_country", "backgroundImage"), "the select keeps its arrow"
  end

  test "the picture stands over the banner's edge, whole" do
    [1280, 390].each do |width|
      use_phone_viewport(width: width, height: 844)
      visit account_path
      assert page.evaluate_script(<<~JS), width.to_s
        (() => {
          const picture = document.querySelector(".ac-ava"), box = picture.getBoundingClientRect();
          const banner = document.querySelector(".ac-ban").getBoundingClientRect();
          return box.top < banner.bottom && document.elementFromPoint(box.left + box.width / 2, box.top + 6) === picture;
        })()
      JS
    end
  end

  test "on a phone the button opens the pages and one tap goes there" do
    use_phone_viewport(width: 390, height: 844)
    visit account_path
    assert_selector "[data-tabs-drawer-here]", text: "Edit profile"
    assert_equal ["rgba(0, 0, 0, 0)", "0px"],
                 [style(".tabs-drawer-bar", "backgroundColor"), style(".tabs-drawer-bar", "borderTopWidth")]
    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer") { click_link "Visibility" }
    assert_selector "[data-tabs-drawer-here]", text: "Visibility"
    assert_field "Who can see your profile"
  end

  test "the current password shows once the e-mail is another one, and goes when it is the same again" do
    visit account_path
    assert_no_field "Current password"
    fill_in "E-mail", with: "next@example.com"
    fill_in "Current password", with: "wrong"
    click_button "Save profile"
    assert_text "Current password is incorrect"
    assert_field "E-mail", with: "next@example.com"
    fill_in "E-mail", with: "Rita@example.com "
    assert_no_field "Current password"
    fill_in "Name", with: "Rita G"
    click_button "Save profile"
    assert_selector "#notices", text: "Account updated."
    assert_equal ["Rita G", "rita@example.com", nil], @user.reload.values_at(:name, :email_address, :unconfirmed_email)
  end

  test "a refusal is in sight on a phone, beside the button that was pressed" do
    use_phone_viewport(width: 390, height: 700)
    User.create!(name: "Other", handle: "taken", email_address: "other@example.com", password: "password123")
    visit account_path
    fill_in "Handle", with: "taken"
    click_button "Save profile"
    box = find("[data-account-save] [role=alert]").native.rect
    top = page.evaluate_script("document.querySelector('[data-account-save] [role=alert]').getBoundingClientRect().top")
    assert_operator top, :>, 0
    assert_operator top + box.height, :<, 700
  end

  test "the judge request page keeps its glass" do
    visit new_judge_request_path
    assert_equal "rgba(30, 34, 39, 0.82)", style("[data-account] .judge-form", "backgroundColor")
    assert_equal FIELD, style("[data-account] .judge-form .field-input", "backgroundColor")
  end

  private

  def style(selector, prop)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json}))[#{prop.to_json}]")
  end
end
