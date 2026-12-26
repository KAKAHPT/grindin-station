# frozen_string_literal: true

require "application_system_test_case"

# The owner's report of 2026-12-25: in a browser that shows no questions the button did nothing.
class AdminOnSiteTest < ApplicationSystemTestCase
  TURNS = [%w[on off], %w[off on]].freeze

  test "an organizer leaves the public list at one press and is back at another, on a computer and a phone" do
    admin = users(:organizer_user).tap { |user| user.update!(admin: true, password: "password123") }
    organizer = EventOrganizer.joins(:user).where.not(users: { handle: nil }).find_by!(listed: true, suspended_at: nil)
    sign_in_as(admin)
    [[1440, 900], [390, 844]].each do |size|
      page.driver.browser.manage.window.resize_to(*size)
      TURNS.each do |before, after|
        press(organizer, before)
        assert_selector "button.switch[data-on-site=#{after}]", visible: :all, minimum: 1
        assert_equal after == "off", organizer.reload.hidden_by_admin
        # Folded again after a press: a line says it is off the site.
        assert_selector "[data-organizer='#{organizer.id}'] summary [data-off-site]", count: after == "off" ? 1 : 0
        visit organizers_path
        assert_equal after == "on", page.has_css?("a[href*='/o/#{organizer.user.handle}']", wait: 1)
      end
    end
  end

  private

  def press(organizer, state)
    visit admin_organizers_path
    find("[data-organizer='#{organizer.id}'] summary").click
    find("form[action*='#{organizer.id}/on_site'] button[data-on-site=#{state}]").click
  end
end
