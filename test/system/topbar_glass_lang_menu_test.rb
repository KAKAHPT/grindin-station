# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-15 (look A): on a computer the top bar is a clearer glass with no grey line under it, and the
# languages are a menu beside the viewer's picture in the site's glass menu look. Phones and tablets keep the bar and
# the EN / PT / ES row in the drawer exactly as they were.
class TopbarGlassLangMenuTest < ApplicationSystemTestCase
  test "computer: no line under the bar; the language menu opens, ticks English and switches to Portuguese" do
    visit events_path

    assert_equal "0px", page.evaluate_script("getComputedStyle(document.querySelector('.topbar')).borderBottomWidth")
    assert_no_selector "[data-lang-switch]", visible: :visible
    menu = find("details[data-lang-menu]")
    menu.find("summary").click
    assert_selector "[data-lang-menu] button.on[data-locale=en]", text: "English"
    find("[data-lang-menu] button[data-locale=pt]").click

    assert_selector "[data-lang-menu] summary", text: "PT"
    assert_selector "[data-topbar] nav a", text: I18n.t("topbar.events", locale: :pt)
    assert_selector "details[data-lang-menu]:not([open])"
  end

  test "computer: Escape and a click outside close the menu" do
    visit events_path
    find("details[data-lang-menu] summary").click
    assert_selector "details[data-lang-menu][open]"
    find("body").send_keys(:escape)
    assert_selector "details[data-lang-menu]:not([open])"
    find("details[data-lang-menu] summary").click
    find("main").click(x: 5, y: 5)
    assert_selector "details[data-lang-menu]:not([open])"
  end

  test "phone: no language menu in the bar; the drawer keeps EN / PT / ES and the bar its line" do
    use_phone_viewport
    visit events_path

    assert_no_selector "details[data-lang-menu]", visible: :visible
    assert_equal "1px", page.evaluate_script("getComputedStyle(document.querySelector('.topbar')).borderBottomWidth")
    find(".topbar-burger").click
    assert_selector "[data-lang-switch] button[data-locale=pt]", text: "PT"
  end
end
