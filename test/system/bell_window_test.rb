# frozen_string_literal: true

require "application_system_test_case"

# The bell's window (owner's window B, 2026-12-24): loose cards. However many there are, Clear and See all stay in sight
# and the list scrolls; a tap between two cards is the window's, never the page's under it.
class BellWindowTest < ApplicationSystemTestCase
  test "many notices scroll above the two buttons, which stay on the screen" do
    open_bell_with(11)

    [[390, 844], [360, 560], [844, 390]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      box = page.evaluate_script(<<~JS)
        (() => {
          const at = s => document.querySelector(s).getBoundingClientRect(), list = document.querySelector(".notif-list");
          return { bottom: at("#notifications-popover").bottom, buttons: at(".notif-foot").top,
                   list: list.getBoundingClientRect().bottom, scrolls: list.scrollHeight > list.clientHeight };
        })()
      JS
      assert_operator box["bottom"], :<, height, "the window ends on the screen at #{width}x#{height}"
      assert_operator box["list"], :<=, box["buttons"] + 0.5
      assert box["scrolls"]
    end
  end

  # A see-through edge let the page's text show on the card being cut: the cards stay solid and darken instead, and
  # only while there is more below. A classic scroll bar made them narrower than the buttons.
  test "the list's cards are solid to its edges, darken while there is more below, and are as wide as the buttons" do
    open_bell_with(11)
    look = <<~JS
      (() => {
        const list = document.querySelector(".notif-list"), s = getComputedStyle(list);
        const fade = getComputedStyle(document.querySelector(".notif-foot"), "::before").backgroundImage;
        return [s.maskImage || s.webkitMaskImage, s.scrollbarWidth, fade.includes("rgb(28, 31, 36)")];
      })()
    JS
    assert_equal ["none", "none", true], page.evaluate_script(look)
    widths = page.evaluate_script("['.notif-item', '.notif-foot'].map(s => document.querySelector(s).offsetWidth)")
    assert_equal widths.first, widths.last

    page.execute_script("document.querySelector('.notif-list').scrollTop = 9999")
    assert_selector ".notif-list:not([data-more])"
    assert_equal ["none", "none", false], page.evaluate_script(look)
    page.execute_script("document.querySelector('.notif-list').scrollTop = 0")
    assert_selector ".notif-list[data-more]"
    use_phone_viewport(width: 390, height: 1700)
    assert_selector ".notif-list:not([data-more])"
  end

  test "a tap between two cards stays in the window, a tap outside closes it" do
    open_bell_with(2)
    first, second = all("[data-popover-notification]").first(2).map { |card| card.native.rect }
    between = ((first.y + first.height) + second.y) / 2
    page.execute_script("document.elementFromPoint(195, #{between}).click()")
    assert_selector "#notifications-popover", visible: :visible
    page.execute_script("document.querySelector('main').click()")
    assert_no_selector "#notifications-popover", visible: :visible
  end

  test "dismissing a card leaves the list where it was and gives the focus to the next one's X" do
    open_bell_with(7)
    use_phone_viewport(width: 390, height: 420)
    page.execute_script("document.querySelector('.notif-list').scrollTop = 100")
    ids = all("[data-popover-notification]").pluck(:id)
    page.execute_script("document.querySelector('##{ids[2]} [data-notification-dismiss]').click()")

    assert_no_selector "##{ids[2]}"
    assert_selector "##{ids[3]} [data-notification-dismiss]:focus"
    assert_equal 100, page.evaluate_script("document.querySelector('.notif-list').scrollTop")

    page.execute_script("document.querySelector('##{ids.last} [data-notification-dismiss]').click()")
    assert_no_selector "##{ids.last}"
    assert_selector "##{ids[5]} [data-notification-dismiss]:focus"
  end

  private

  def open_bell_with(count)
    user = users(:player_one)
    count.times { |i| Notification.create!(user: user, kind: "result_contested", created_at: i.minutes.ago) }
    use_phone_viewport
    sign_in_as(user)
    visit events_path
    find("[data-notifications-bell]").click
    assert_selector "turbo-frame#notifications_popover[complete]", visible: :all
    assert_selector "[data-popover-notification]", count: [count, 8].min
  end
end
