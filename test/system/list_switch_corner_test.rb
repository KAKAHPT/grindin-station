# frozen_string_literal: true

require "application_system_test_case"

# The Upcoming · Past switch sits in the bottom-right corner of the list banner (Events, Tournaments, Leagues), on a
# computer and on a phone, clear of the title and the lead (owner, 2026-12-06).
class ListSwitchCornerTest < ApplicationSystemTestCase
  # From 1280 px /events has no banner (owner, 2026-12-15; the switch is on the filter bar there), so a tablet.
  test "on a tablet the switch sits in the banner's bottom-right corner" do
    page.current_window.resize_to(1024, 900)
    visit events_path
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
