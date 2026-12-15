# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-15 (later that day): My events' Upcoming · Past · Saved is no longer a pick list. On a
# phone it is three equal buttons, each with its icon, in one glass bar, as Up next's List · Calendar · Week on
# Organizer mode. Computers keep the switch.
class MyEventsTabsMenuTest < ApplicationSystemTestCase
  NO_SIDEWAYS = "document.documentElement.scrollWidth === document.documentElement.clientWidth"
  CUT_LABELS = <<~JS
    [...document.querySelectorAll("[data-my-lists] a")].filter((link) => {
      const word = link.querySelector("span");
      return word.scrollWidth > word.clientWidth || link.scrollWidth > link.clientWidth;
    }).length
  JS

  setup do
    @user = User.create!(name: "Tab Tester", email_address: "kk-tabs@example.com", password: "password123")
    event = TournamentBuilder.build(players: 4, state: :registration_open,
                                    organizer: event_organizers(:standard_organizer))
    SavedEvent.create!(user: @user, event: event)
    sign_in_as(@user)
  end

  test "on a phone the lists are three equal buttons with their icons, and a tap opens one" do
    use_phone_viewport
    visit my_events_path

    assert_no_selector "[data-tabs-drawer-open]", visible: :visible
    assert_no_selector "[data-my-tabs]", visible: :visible
    labels = [I18n.t("my_events.tab_upcoming", count: 0), I18n.t("my_events.tab_past", count: 0),
              I18n.t("my_events.tab_saved", count: 1)]
    within("[data-my-lists]") do
      links = all("a", count: 3)
      assert_equal labels, links.map(&:text)
      assert(links.all? { |link| link.has_css?("svg use", visible: :all) }, "a button has no icon")
      widths = links.map { |link| link.evaluate_script("this.getBoundingClientRect().width") }
      assert_operator widths.max - widths.min, :<=, 1, "the buttons are not one width"
      assert_selector "a[aria-current=page]", count: 1, text: labels.first
      click_on labels.second
    end

    assert_current_path(/show=past/)
    assert_selector "[data-my-lists] a[aria-current=page]", count: 1, text: labels.second
    assert page.evaluate_script(NO_SIDEWAYS), "the page scrolls sideways"
  end

  test "on a small phone in Portuguese and Spanish every word fits whole" do
    use_phone_viewport(width: 360, height: 780)
    %w[pt es].each do |locale|
      visit my_events_path(locale: locale)
      assert_selector "[data-my-lists] a", count: 3
      assert_equal 0, page.evaluate_script(CUT_LABELS), "a label is cut in #{locale}"
      assert page.evaluate_script(NO_SIDEWAYS), "the page scrolls sideways in #{locale}"
    end
  end

  test "on a computer the switch stays and the phone bar is hidden" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit my_events_path
    assert_selector "[data-my-tabs] a", count: 3
    assert_no_selector "[data-my-lists]", visible: :visible
  end
end
