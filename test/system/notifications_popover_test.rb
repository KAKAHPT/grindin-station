# frozen_string_literal: true

require "application_system_test_case"

# The bell opens a pop-up of the unread notifications instead of a page; each one can be dismissed there, and the
# bell's count follows. "See all" still opens the notifications page.
class NotificationsPopoverTest < ApplicationSystemTestCase
  test "the bell opens the pop-up, a notification is dismissed there and the count drops" do
    user = users(:player_one)
    user.update!(password: "password123")
    2.times { Notification.create!(user: user, kind: "result_contested") }
    sign_in_as(user)
    visit events_path

    find("[data-notifications-bell]").click
    assert_current_path events_path, ignore_query: true
    # The rows come with the page, then the lazy frame loads and draws them again: a click in between hit a row that
    # was gone (a stale element on CI, 2026-12-15).
    assert_selector "turbo-frame#notifications_popover[complete]", visible: :all
    assert_selector "[data-popover-notification]", count: 2
    assert_selector "[data-notifications-bell] [data-unread-count]", text: "2"

    first("[data-notification-dismiss]").click
    assert_selector "[data-popover-notification]", count: 1
    assert_selector "[data-notifications-bell] [data-unread-count]", text: "1"

    # The bell opens again after a dismiss (the frame keeps its source) and shows the one left.
    find("body").send_keys(:escape)
    assert_no_selector "#notifications-popover", visible: :visible
    find("[data-notifications-bell]").click
    assert_selector "[data-popover-notification]", count: 1

    find("[data-notifications-dismiss-all]").click
    assert_selector "[data-notifications-none]"
    assert_no_selector "[data-notifications-bell] [data-unread-count]"
    assert_equal 0, user.unread_notifications_count

    find("body").send_keys(:escape)
    assert_no_selector "#notifications-popover", visible: :visible
    assert_equal "false", find("[data-notifications-bell]")["aria-expanded"]
  end

  # Owner on a phone, 2026-12-15: the bell was slow to open. On every page the first tap opened an empty sliver
  # that filled only once the server answered (the rows were loaded on that tap). The rows now come with the page,
  # so the pop-up is whole the moment it opens, on a slow network too; it still asks for fresh rows behind them.
  test "the first tap on a page opens the pop-up whole at once, on a slow network" do
    user = users(:player_one)
    3.times { Notification.create!(user: user, kind: "result_contested") }
    use_phone_viewport
    sign_in_as(user)
    visit events_path
    page.driver.browser.execute_cdp("Network.enable")
    network(latency: 800, downloadThroughput: 500_000, uploadThroughput: 250_000)
    rows = page.evaluate_script(<<~JS)
      (() => { document.querySelector("[data-notifications-bell]").click();
               const pop = document.getElementById("notifications-popover");
               return [pop.hidden, pop.querySelectorAll("[data-popover-notification]").length,
                       Math.round(pop.getBoundingClientRect().height) > 150]; })()
    JS
    assert_equal [false, 3, true], rows, "open, with its three rows, at once"
  ensure
    network(latency: 0, downloadThroughput: -1, uploadThroughput: -1)
  end

  test "the fresh rows leave the list where the reader scrolled it; opened again it starts at the top" do
    user = users(:player_one)
    11.times { |i| Notification.create!(user: user, kind: "result_contested", created_at: i.minutes.ago) }
    use_phone_viewport(width: 390, height: 600)
    sign_in_as(user)
    visit events_path
    page.driver.browser.execute_cdp("Network.enable")
    network(latency: 1200, downloadThroughput: 500_000, uploadThroughput: 250_000)

    2.times do
      find("[data-notifications-bell]").click
      assert_equal 0, page.evaluate_script("document.querySelector('.notif-list').scrollTop")
      page.execute_script("Object.assign(document.querySelector('.notif-list'), { id: 'old-rows', scrollTop: 150 })")
      assert_no_selector "#old-rows", wait: 10
      assert_equal 150, page.evaluate_script("document.querySelector('.notif-list').scrollTop")
      find("body").send_keys(:escape)
      assert_no_selector "#notifications-popover", visible: :visible
    end
  ensure
    network(latency: 0, downloadThroughput: -1, uploadThroughput: -1)
  end

  private

  def network(**conditions)
    page.driver.browser.execute_cdp("Network.emulateNetworkConditions", offline: false, **conditions)
  end
end
