# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-15: the account page still wore the old look (grey boxes under dark title bands, almost
# white fields). It now wears the glass of Organizer mode's About and the event forms: glass boxes with a hairline
# under a white title, dark glass fields with white letters, glass buttons; Delete account keeps a red title.
class AccountGlassTest < ApplicationSystemTestCase
  GLASS = "rgba(30, 34, 39, 0.82)"
  FIELD = "rgba(255, 255, 255, 0.06)"
  WHITE = "rgb(255, 255, 255)"
  FIELDS = %w[#user_name #user_country .file-field].freeze
  SIZES = [nil, [390, 844], [360, 780]].freeze
  BOXES = <<~JS
    [...document.querySelectorAll("[data-account] section.card")].map((box) => {
      const title = box.querySelector(":scope > .card-title");
      return [getComputedStyle(box).backgroundColor, getComputedStyle(title).backgroundColor, getComputedStyle(title).color];
    })
  JS
  STYLE = <<~JS
    (selector, prop) => getComputedStyle(document.querySelector(selector))[prop]
  JS

  setup do
    @user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    sign_in_as(@user)
  end

  test "every box, field and button of the account page is glass, on a computer and on phones" do
    SIZES.each do |size|
      use_phone_viewport(width: size[0], height: size[1]) if size
      visit account_path
      where = size ? "#{size[0]} px" : "computer"
      boxes = page.evaluate_script(BOXES)
      assert_operator boxes.size, :>=, 3
      boxes.each_with_index do |(box, band, _), i|
        assert_equal GLASS, box, "box #{i + 1} is glass (#{where})"
        assert_equal "rgba(0, 0, 0, 0)", band, "box #{i + 1} has no title band (#{where})"
      end
      assert_equal WHITE, boxes.first.last, "the titles are white (#{where})"

      FIELDS.each do |field|
        assert_equal FIELD, style(".card-soft #{field}", "backgroundColor"), "#{field} is dark glass (#{where})"
      end
      assert_equal WHITE, style("#user_name", "color"), "white letters (#{where})"
      assert_not_equal "none", style("#user_country", "backgroundImage"), "the select keeps its arrow (#{where})"
      assert_equal WHITE, style("[data-account] .field label", "color"), "labels are white (#{where})"
      assert_equal WHITE, style("[data-account] .form-help", "color"), "help lines are white (#{where})"
      assert_equal FIELD, style("[data-account-cedhpt] .btn-secondary", "backgroundColor"), "glass button (#{where})"
      assert_equal "rgb(248, 113, 113)", style("[data-account-delete] > .card-title", "color"), "Delete stays red"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "no sideways scroll"
    end
  end

  test "the judge request page, reached from the account, wears the same glass" do
    visit new_judge_request_path
    assert_equal GLASS, style("[data-account] .judge-form", "backgroundColor")
    assert_equal FIELD, style("[data-account] .judge-form .field-input", "backgroundColor")
  end

  private

  def style(selector, prop)
    page.evaluate_script("(#{STYLE})(#{selector.to_json}, #{prop.to_json})")
  end
end
