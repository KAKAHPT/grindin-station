# frozen_string_literal: true

require "application_system_test_case"

# The owner's report of 2026-12-25: in a browser that shows no questions the button did nothing.
class AdminOnSiteTest < ApplicationSystemTestCase
  TURNS = [%w[on off Off], %w[off on On]].freeze

  test "an organizer leaves the public list at one press and is back at another, on a computer and a phone" do
    admin = users(:organizer_user).tap { |user| user.update!(admin: true, password: "password123") }
    organizer = EventOrganizer.joins(:user).where.not(users: { handle: nil }).find_by!(listed: true, suspended_at: nil)
    sign_in_as(admin)
    [[1440, 900], [390, 844]].each do |size|
      page.driver.browser.manage.window.resize_to(*size)
      TURNS.each do |before, after, word|
        press(organizer, before)
        assert_selector "button[data-on-site=#{after}]", text: word, visible: :all, minimum: 1
        assert_equal after == "off", organizer.reload.hidden_by_admin
        if size.first < 600 && after == "off"
          assert_selector "tr[data-organizer='#{organizer.id}'] [data-off-site]",
                          count: 1
        end
        visit organizers_path
        assert_equal after == "on", page.has_css?("a[href*='/o/#{organizer.user.handle}']", wait: 1)
      end
    end
  end

  private

  def press(organizer, state)
    visit admin_organizers_path
    page.execute_script("window.confirm = () => false")
    button = "form[action*='#{organizer.id}/on_site'] button[data-on-site=#{state}]"
    unless has_css?(button, wait: 1)
      find("tr[data-organizer='#{organizer.id}'] button[aria-controls]", match: :first).click
    end
    find(button).click
  end
end
