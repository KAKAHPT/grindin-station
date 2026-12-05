# frozen_string_literal: true

require "application_system_test_case"

# The viewer's menu and the bell's pop-up never show together (owner, 2026-12-05): on an iPhone a tap on the picture
# focuses it (its menu opens on focus) and a tap on the bell leaves that focus in place, so both stayed open. Opening
# the notifications closes the menu; opening the menu closes the notifications.
class TopbarOnePopupTest < ApplicationSystemTestCase
  setup do
    use_phone_viewport
    sign_in_as users(:player_one)
    visit events_path
  end

  test "opening the notifications closes the viewer's menu" do
    # A tap on the picture: the trigger has focus and the menu shows.
    page.execute_script("document.querySelector('.topbar-me-trigger').focus()")
    assert_selector "[data-user-menu-panel]", visible: :visible

    # A tap on the bell that, as on iOS, does not move the focus.
    page.execute_script("document.querySelector('[data-notifications-bell]').click()")
    assert_selector "#notifications-popover", visible: :visible
    assert_no_selector "[data-user-menu-panel]", visible: :visible
  end

  test "opening the viewer's menu closes the notifications" do
    find("[data-notifications-bell]").click
    assert_selector "#notifications-popover", visible: :visible

    page.execute_script("document.querySelector('.topbar-me-trigger').focus()")
    assert_selector "[data-user-menu-panel]", visible: :visible
    assert_no_selector "#notifications-popover", visible: :visible
  end
end
