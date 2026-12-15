# frozen_string_literal: true

require "application_system_test_case"

# From 640 px up the organizer's figures (Events · Followers · Circuits) sit in a glass panel in the banner's bottom
# right corner. Between 640 and 1279 px a long name ran under that panel and the @handle beside it was covered
# (full check, 2026-12-15): the name and the @handle must keep clear of the figures at every width.
class OrganizerHeaderTabletTest < ApplicationSystemTestCase
  OVERLAP = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect();
      const stats = box(document.querySelector("[data-organizer-stats]"));
      const card = box(document.querySelector("[data-organizer-header]"));
      const hit = (el) => { const r = box(el); return !(r.right <= stats.left || r.left >= stats.right || r.bottom <= stats.top || r.top >= stats.bottom); };
      return { name: hit(document.querySelector("[data-organizer-header] h1")),
               handle: hit(document.querySelector("[data-organizer-player]")),
               inside: stats.right <= card.right && stats.bottom <= card.bottom,
               overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
    })()
  JS

  setup do
    user = User.create!(name: "Templars Arena Gamecenter Porto", password: "password123",
                        email_address: "org-#{SecureRandom.hex(3)}@example.com", handle: "templars-arena-gamecenter")
    EventOrganizer.create!(user: user)
  end

  test "the name and the @handle keep clear of the figures on tablets and computers" do
    [640, 768, 900, 1024, 1180, 1280, 1440].each do |width|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                      width: width, height: 900, deviceScaleFactor: 1, mobile: false)
      visit organizer_profile_path("templars-arena-gamecenter")
      assert_selector "[data-organizer-stats] [data-stat=followers]"

      seen = page.evaluate_script(OVERLAP)
      assert_not seen["name"], "the name runs under the figures at #{width} px"
      assert_not seen["handle"], "the @handle sits under the figures at #{width} px"
      assert seen["inside"], "the figures leave the card at #{width} px"
      assert_operator seen["overflow"], :<=, 0, "the page scrolls sideways at #{width} px"
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
