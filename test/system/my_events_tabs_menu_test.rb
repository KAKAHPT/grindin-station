# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-15: My events' Upcoming · Past · Saved is the pick list the event pages use (option E1):
# one button with the gold four squares, the open list's name and a caret, opening a short glass list right under
# it. Computers keep the switch.
class MyEventsTabsMenuTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Tab Tester", email_address: "kk-tabs@example.com", password: "password123")
    event = TournamentBuilder.build(players: 4, state: :registration_open,
                                    organizer: event_organizers(:standard_organizer))
    SavedEvent.create!(user: @user, event: event)
    sign_in_as(@user)
  end

  test "on a phone the lists are one gold tile button that opens them under it" do
    use_phone_viewport
    visit my_events_path
    assert_no_selector "[data-my-tabs]", visible: :visible
    button = find("[data-my-tabs-menu] [data-tabs-drawer-open]")
    assert_selector "[data-my-tabs-menu] [data-tabs-drawer-here]", text: I18n.t("my_events.tab_upcoming", count: 0)
    assert button.has_css?(".tabs-drawer-tile use[href$='#squares-four']", visible: :all)

    button.click
    within("[data-my-tabs-menu] .tabs-drawer") do
      assert_selector "a.on[aria-current=page]", text: I18n.t("my_events.tab_upcoming", count: 0)
      assert_selector "a .tab-icon", count: 3
      find("a", text: I18n.t("my_events.tab_past", count: 0)).click
    end
    assert_current_path(/show=past/)
    assert_selector "[data-my-tabs-menu] [data-tabs-drawer-here]", text: I18n.t("my_events.tab_past", count: 0)
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth")
  end

  test "on a computer the switch stays and the button is hidden" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit my_events_path
    assert_selector "[data-my-tabs] a", count: 3
    assert_no_selector "[data-my-tabs-menu] [data-tabs-drawer-open]", visible: :visible
  end
end
