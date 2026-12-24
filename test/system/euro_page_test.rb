# frozen_string_literal: true

require "application_system_test_case"

# /euro in a real browser: the map obeys the content security policy, a phone never scrolls sideways and the logo
# stands still for a visitor who asked for less motion.
class EuroPageTest < ApplicationSystemTestCase
  setup do
    @championship = Euro::Championship.current
    @championship.update!(
      season: "2027/28", city: "Roma", country: "IT", venue: "Palazzo dei Congressi",
      address: "Piazza John Kennedy 1", latitude: 41.8359, longitude: 12.4781, seats: 400,
      starts_on: Date.new(2028, 6, 3), ends_on: Date.new(2028, 6, 4),
      how_to_qualify: "Play a circuit event.\n\nFinish in the ticket places.\n\nConfirm your ticket.",
      about: "The season's closing event of competitive Commander in Europe.",
      schedule: [{ "day" => "2028-06-03", "title" => "Swiss rounds", "lines" => ["09:00 Player meeting"] }]
    )
    @championship.logo.attach(io: file_fixture("cover1.jpg").open, filename: "logo.jpg", content_type: "image/jpeg")
  end

  test "the page and its map log no CSP violation" do
    visit euro_path
    assert_selector "[data-euro-hero] h1", text: "cEDH European Championship"
    click_on "About the event"
    assert_selector "[data-euro-final] iframe"
    assert_selector "[data-euro-day]"

    messages = page.driver.browser.logs.get(:browser).map(&:message)
    assert_empty messages.grep(/Content Security Policy|Content-Security-Policy/i)
  end

  test "come to from another page the map is let in too, and the page's tabs do not load it whole" do
    visit privacy_path
    page.execute_script("Turbo.visit(arguments[0])", euro_path)
    assert_selector "[data-euro-hero]"
    page.execute_script("window.sameDocument = true")
    click_on "About the event"
    assert_selector "[data-euro-final] iframe"

    assert page.evaluate_script("window.sameDocument === true")
    messages = page.driver.browser.logs.get(:browser).map(&:message)
    assert_empty messages.grep(/Content Security Policy|Content-Security-Policy/i)
  end

  test "on a phone nothing scrolls sideways, on either tab" do
    use_phone_viewport

    [euro_path, euro_path(tab: "about")].each do |path|
      visit path
      assert_selector "[data-euro-hero]"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), path
    end
  end

  test "the city's letters come in one by one, and nothing moves with reduced motion" do
    visit euro_path
    assert_selector ".lg-city span", count: 4
    assert_not_equal "none", page.evaluate_script("getComputedStyle(document.querySelector('.lg-in')).animationName")

    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia",
                                    features: [{ name: "prefers-reduced-motion", value: "reduce" }])
    visit euro_path
    assert_selector ".lg-city span", count: 4
    assert_equal "none", page.evaluate_script("getComputedStyle(document.querySelector('.lg-in')).animationName")
    assert_equal "1", page.evaluate_script("getComputedStyle(document.querySelector('.lg-city span')).opacity")
  ensure
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
  end
end
