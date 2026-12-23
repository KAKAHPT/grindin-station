# frozen_string_literal: true

require "application_system_test_case"

# The top bar holds the mark alone, on every screen, with no word beside it (owner, 2026-12-23), level with the links.
class TopbarStationTest < ApplicationSystemTestCase
  test "the top bar shows the mark alone, on a computer and on a phone" do
    [nil, :phone].each do |screen|
      use_phone_viewport if screen
      visit events_path
      assert_selector ".topbar-brand .gsm", visible: :visible, count: 1
      assert_no_selector ".topbar-brand .gsl", visible: :all
      assert_in_delta middle_of(".topbar-in"), middle_of(".topbar-brand .gsm"), 1.5
      assert_equal 26, find(".topbar-brand .gsm").rect.height.round, "a little smaller than the 32 px it had"
      assert_operator find(".topbar-brand").rect.height, :>=, 32, "the tap keeps its room"
    end
  end

  # Owner, 2026-12-08: on a computer too, Sign in in the top bar is white with black text.
  test "on a computer the top bar's Sign in is white with black text" do
    visit root_path

    sign = page.evaluate_script(<<~JS)
      (() => { const style = getComputedStyle(document.querySelector("a[data-topbar-sign-in]")); return [style.backgroundColor, style.color] })()
    JS
    assert_equal ["rgb(255, 255, 255)", "rgb(17, 19, 22)"], sign
  end

  private

  def middle_of(part)
    page.evaluate_script(<<~JS)
      (({ top, bottom }) => (top + bottom) / 2)(document.querySelector("#{part}").getBoundingClientRect())
    JS
  end
end
