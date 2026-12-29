# frozen_string_literal: true

require "application_system_test_case"

# The small things that answer the person (2026-12-28).
class HandMadeDetailsTest < ApplicationSystemTestCase
  setup { @user = users(:player_one).tap { |user| user.update!(password: "password123") } }

  test "pressed, a button shrinks a little" do
    sign_in_as @user
    visit events_path
    button = first(".btn", visible: :visible)
    page.driver.browser.action.click_and_hold(button.native).perform
    sleep 0.3
    assert_equal "0.97", page.evaluate_script("getComputedStyle(arguments[0]).scale", button)
  ensure
    page.driver.browser.action.move_by(0, 300).release.perform
  end

  test "the chosen filters fade at their end on a phone, until it is reached" do
    use_phone_viewport(width: 360)
    visit events_path(play: "multiplayer", country: "PT", q: "European Championship League in Lisbon")
    row = "[data-filter-chips]"
    assert_selector "#{row}[data-more]"
    assert_match(/linear-gradient/, mask(row))
    page.execute_script("document.querySelector('#{row}').scrollLeft = 9999")
    assert_selector "#{row}:not([data-more])"
    assert_equal "none", mask(row)
    # One taken out: the row is drawn again in its place, and still fades.
    within(row) { first("[data-chip]:not([data-phone-chip]) a").click }
    assert_selector "#{row}[data-more]"
  end

  test "saving an event fills its bookmark before the site answers, and empties it when it was not sent" do
    event = events(:medium_tournament)
    sign_in_as @user
    visit events_path(view: "grid")
    button = ".lp-evr-cov [data-save-event='#{event.id}'] button"
    cut_the_network(button)
    find(button, match: :first).click
    assert_selector ".notice-alert"
    assert_equal "true", page.evaluate_script("window.atOnce")
    assert_selector "#{button}[aria-pressed=false]", minimum: 1
    page.execute_script("window.fetch = window.realFetch")
    find(button, match: :first).click
    assert_selector "#{button}[aria-pressed=true]", minimum: 1
    assert SavedEvent.exists?(user: @user, event: event)
  end

  test "two notices closed one right after the other both leave, and one that was not sent comes back" do
    3.times { Notification.create!(user: @user, kind: "event_canceled", subject: events(:medium_tournament)) }
    sign_in_as @user
    visit events_path
    find("[data-notifications-bell]").click
    assert_selector "#notifications_popover[complete]" # the fresh rows are in
    assert_selector "[data-popover-notification]", count: 3
    first("[data-notification-dismiss]").click
    Timeout.timeout(5) { sleep 0.01 until @user.notifications.unread.count == 2 }
    page.execute_script("[...document.querySelectorAll('[data-notification-dismiss]')].at(-1).click()")
    assert_selector "[data-popover-notification]", count: 1
    assert_equal 1, @user.notifications.unread.count

    cut_the_network
    find("[data-notification-dismiss]").click
    assert_selector ".notice-alert"
    # Read in one go, until it is back: the bell may draw the card again between two steps.
    back = <<~JS
      ((card) => card && getComputedStyle(card).opacity === "1" && !card.style.overflow && card.offsetHeight > 40)(
        document.querySelector("[data-popover-notification]"))
    JS
    Timeout.timeout(5) { sleep 0.05 until page.evaluate_script(back) }
    assert_selector "[data-popover-notification]", count: 1
  end

  private

  # Notes how the button looks as the request leaves.
  def cut_the_network(button = "body")
    page.execute_script(<<~JS, button)
      const button = arguments[0]
      window.realFetch = window.fetch
      window.addEventListener("unhandledrejection", (event) => event.preventDefault())
      window.fetch = () => { window.atOnce = document.querySelector(button).getAttribute("aria-pressed"); return Promise.reject(new TypeError("off")) }
    JS
  end

  def mask(selector)
    page.evaluate_script("getComputedStyle(document.querySelector('#{selector}')).maskImage")
  end
end
