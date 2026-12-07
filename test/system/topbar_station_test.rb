# frozen_string_literal: true

require "application_system_test_case"

# On a computer the top bar shows the word STATION from the logo beside the G tile, on the nav links' baseline;
# a phone keeps the G tile alone (owner, 2026-12-07).
class TopbarStationTest < ApplicationSystemTestCase
  BASELINE = <<~JS
    (selector => {
      const probe = document.createElement("i");
      probe.style.cssText = "display:inline-block;width:0;height:0;vertical-align:baseline";
      document.querySelector(selector).appendChild(probe);
      const y = probe.getBoundingClientRect().top;
      probe.remove();
      return y;
    })
  JS

  test "a computer shows STATION beside the G, on the line of the nav links" do
    visit events_path
    assert_selector ".topbar-brand .topbar-station .gsl-station", visible: :visible
    station = page.evaluate_script("#{BASELINE}('.topbar-station .gsl-station span')")
    home = page.evaluate_script("#{BASELINE}('.topbar-links a span')")
    assert_in_delta home, station, 1.0
  end

  test "a phone keeps the G tile alone" do
    use_phone_viewport
    visit events_path
    assert_selector ".topbar-brand .gslogo", visible: :visible
    assert_no_selector ".topbar-station", visible: :visible
  end
end
