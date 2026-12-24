# frozen_string_literal: true

require "application_system_test_case"

# The Upcoming · Past switch sits in the bottom-right corner of the list banner (Tournaments, Leagues), on a tablet and
# on a phone, clear of the title and the lead (owner, 2026-12-06). From 1280 px there is no banner: the title and the
# switch are on one line (owner, 2026-12-24).
class ListSwitchCornerTest < ApplicationSystemTestCase
  test "on a computer Tournaments, Leagues and Upcoming events open with one line, no banner" do
    page.current_window.resize_to(1440, 900)
    [tournaments_path, leagues_path, upcoming_events_path].each do |path|
      visit path
      assert_selector "[data-list-header] h1", count: 1
      assert_no_selector ".evb-lead"
      assert_no_selector ".evb-art"
      assert_operator find("[data-list-header]").evaluate_script("this.getBoundingClientRect().height"), :<=, 40, path
    end
    visit tournaments_path
    title, seg =
      ["h1", "[data-list-filter]"].map do |selector|
      page.evaluate_script("document.querySelector('[data-list-header] #{selector}').getBoundingClientRect().toJSON()")
    end
    assert_in_delta title["top"] + (title["height"] / 2), seg["top"] + (seg["height"] / 2), 1, "on one line"
    assert_in_delta 24, title["left"], 1
    assert_in_delta 24, page.evaluate_script("document.documentElement.clientWidth") - seg["right"], 1
  end

  test "on a tablet the switch sits in the banner's bottom-right corner" do
    page.current_window.resize_to(1024, 900)
    visit tournaments_path
    assert_in_corner
  ensure
    page.current_window.resize_to(1280, 960)
  end

  test "on a phone the switch sits in the banner's bottom-right corner, clear of the text" do
    use_phone_viewport(width: 390, height: 844)
    visit tournaments_path # /events has no banner on a phone (events_phone_bar_test)
    assert_in_corner
  end

  test "the switch still changes the list" do
    visit events_path
    find("[data-list-filter] a", text: I18n.t("lists.past")).click
    assert_current_path(/filter=past/)
    assert_selector "[data-list-filter] a.seg-on", text: I18n.t("lists.past")
  end

  private

  def assert_in_corner
    box = banner_boxes
    banner, seg = box.values_at("banner", "seg")
    assert_operator banner["right"] - seg["right"], :<=, 24, "the switch hugs the banner's right edge"
    assert_operator banner["bottom"] - seg["bottom"], :<=, 24, "the switch hugs the banner's bottom edge"
    assert_clear_of_text(box)
  end

  def assert_clear_of_text(box)
    banner, seg = box.values_at("banner", "seg")
    assert_operator seg["left"], :>, banner["left"] + (banner["width"] / 2), "the switch is on the right half"
    %w[title lead].each do |text|
      other = box[text]
      assert seg["top"] >= other["bottom"] || seg["left"] >= other["right"], "the switch does not cover the #{text}"
    end
  end

  def banner_boxes
    find("[data-list-filter]")
    page.evaluate_script(<<~JS)
      (() => {
        const rect = (selector) => document.querySelector(selector).getBoundingClientRect().toJSON();
        return { banner: rect("[data-list-header]"), seg: rect("[data-list-filter]"),
                 title: rect("[data-list-header] h1"), lead: rect("[data-list-header] .evb-lead") };
      })()
    JS
  end
end
