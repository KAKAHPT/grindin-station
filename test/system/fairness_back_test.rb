# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-24: the button at the foot of /fairness opened the Home at the film, which had taken the seats' old
# place; it opens the seats, their small title clear of the top bar.
class FairnessBackTest < ApplicationSystemTestCase
  test "the seat tests' button goes back to the seats on the landing, on a computer and on a phone" do
    [nil, :phone].each do |screen|
      use_phone_viewport if screen
      visit fairness_path
      find("a[href$='#proof']").click

      assert_selector "[data-home-section=pairings] h1"
      deadline = 5.seconds.from_now
      sleep 0.1 until room_under_bar.between?(0, 60) || Time.current > deadline
      assert_includes 0..60, room_under_bar, screen.inspect
    end
  end

  private

  def room_under_bar
    page.evaluate_script(<<~JS)
      document.querySelector("[data-home-section=pairings] .hc-eyebrow").getBoundingClientRect().top -
        document.querySelector(".topbar").getBoundingClientRect().bottom
    JS
  end
end
