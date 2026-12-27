# frozen_string_literal: true

require "application_system_test_case"

# The head of the list pages without the banner of cards (owner, 2026-12-27): on phones and tablets the title, on the
# page's left edge, with Upcoming · Past on the same line at the right edge, inside the screen in the three languages.
class ListHeadLookTest < ApplicationSystemTestCase
  SIZES = [[320, 700], [344, 800], [360, 800], [390, 844], [820, 1100], [1440, 900]].freeze
  LOCALES = %w[en pt es].freeze
  HEAD = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect(), head = document.querySelector("[data-list-header]");
      const title = box(head.querySelector("h1")), seg = head.querySelector("[data-list-filter]");
      const right = document.documentElement.clientWidth - (seg ? box(seg).right : document.documentElement.clientWidth - title.left);
      const middle = (rect) => rect.top + rect.height / 2;
      return { height: box(head).height <= (head.querySelector("p") ? 90 : 48), left: title.left, right,
               line: !seg || (Math.abs(middle(box(seg)) - middle(title)) < 14 && title.right <= box(seg).left),
               size: getComputedStyle(head.querySelector("h1")).fontSize };
    })()
  JS

  test "the title and Upcoming · Past are one line at every width" do
    SIZES.each do |width, height|
      use_width(width, height)
      LOCALES.each do |locale|
        [tournaments_path(locale: locale), leagues_path(locale: locale), upcoming_events_path(locale: locale)]
          .each { |path| assert_head(path, width) }
      end
    end
  ensure
    page.current_window.resize_to(1280, 960)
  end

  # /events: the bar or the Filters drawer has the switch, so Tab and a screen reader must not meet it twice.
  test "a head kept for screen readers keeps only its title" do
    [390, 1440].each do |width|
      use_width(width, 900)
      visit events_path
      assert_selector "[data-list-header] h1", visible: :all, text: "Events"
      assert_equal "none", page.evaluate_script(
        "getComputedStyle(document.querySelector('[data-list-header] [data-list-filter]')).display"
      ), "at #{width}"
    end
  ensure
    page.current_window.resize_to(1280, 960)
  end

  test "the switch still changes the list" do
    visit events_path
    find("[data-list-filter] a", text: I18n.t("lists.past")).click
    assert_current_path(/filter=past/)
    assert_selector "[data-list-filter] a.seg-on", text: I18n.t("lists.past")
  end

  private

  def use_width(width, height)
    return use_phone_viewport(width: width, height: height) if width < 640

    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.current_window.resize_to(width, height)
  end

  def assert_head(path, width)
    visit path
    assert_selector "[data-list-header] h1", count: 1
    head = page.evaluate_script(HEAD)
    edge = head["left"]

    assert head["height"], "#{path} at #{width}: #{head}"
    assert head["line"], "#{path} at #{width}: #{head}"
    assert_includes 15..25, edge, path
    assert_in_delta edge, head["right"], 1, "#{path} at #{width}: #{head}"
    assert_equal (width.between?(360, 1279) ? "24px" : "20px"), head["size"]
  end
end
