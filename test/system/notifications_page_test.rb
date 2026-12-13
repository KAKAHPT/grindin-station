# frozen_string_literal: true

require "application_system_test_case"

# The notifications page, owner's option B (2026-12-13): the X on a notice far down the list marks it read in place;
# the page does not jump to the top and the bell's count follows. Nothing scrolls sideways on a phone.
class NotificationsPageSystemTest < ApplicationSystemTestCase
  setup do
    @user = users(:player_one)
    @user.update!(password: "password123")
    @notices =
      Array.new(14) do |i|
        Notification.create!(user: @user, kind: "result_contested", created_at: (i * 10).minutes.ago)
      end
  end

  test "on a phone the X far down the list keeps the page where it was" do
    use_phone_viewport(width: 390, height: 700)
    sign_in_as(@user)
    visit notifications_path

    assert_selector "[data-notifications-bell] [data-unread-count]", text: "14"
    last = @notices.last
    page.execute_script("document.getElementById('notification_#{last.id}').scrollIntoView({ block: 'center' }); " \
                        "window.__body = document.body")
    before = page.evaluate_script("window.scrollY")
    assert_operator before, :>, 300

    find("#notification_#{last.id} [data-notification-page-dismiss]").click

    assert_no_selector "#notification_#{last.id}[data-unread]"
    assert_selector "#notification_#{last.id}"
    assert_selector "[data-notifications-bell] [data-unread-count]", text: "13"
    assert_selector "[data-notifications-filter] a", text: "Unread · 13"
    assert_in_delta before, page.evaluate_script("window.scrollY"), 2
    assert page.evaluate_script("window.__body === document.body"), "the page was loaded again"
    assert_not page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth"),
               "the page scrolls sideways"
  end

  test "Unread and All switch the list" do
    @notices.first(10).each { |notice| notice.update!(read_at: Time.current) }
    sign_in_as(@user)
    visit notifications_path

    click_link "Unread · 4"

    assert_selector "[data-notification]", count: 4
    click_link "All"
    assert_selector "[data-notification]", count: 14
  end
end
