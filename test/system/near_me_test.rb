# frozen_string_literal: true

require "application_system_test_case"
require "support/near_places"

# Near me in a real browser, with where it is and its yes or no set by the test.
class NearMeSystemTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include NearPlaces

  setup do
    Event.update_all(unlisted: true) # rubocop:disable Rails/SkipsModelValidations -- only this test's events
    event_in("Porto", "Porto Cup", starts: 1.day.from_now)
    event_in("Setúbal", "Setúbal Cup", starts: 2.days.from_now)
    event_in("Lisboa", "Lisboa Cup", starts: 3.days.from_now)
  end

  teardown { browser.execute_cdp("Browser.resetPermissions") }

  def browser = page.driver.browser

  def located(answer)
    visit events_path
    origin = page.evaluate_script("location.origin")
    browser.execute_cdp("Browser.setPermission", permission: { name: "geolocation" }, setting: answer, origin: origin)
    browser.execute_cdp("Emulation.setGeolocationOverride", latitude: 38.7223, longitude: -9.1393, accuracy: 50)
  end

  def names = page.evaluate_script(<<~JS).uniq
    [...document.querySelectorAll("[data-upcoming-event] .lp-evr-t a")].filter((a) => a.checkVisibility()).map((a) => a.textContent.trim())
  JS

  def open_filters
    # On a phone held sideways the drawer left open opens by itself on the next visit.
    find("[data-filter-fold-toggle]").click unless has_css?("#filter-fold-panel[data-open]", wait: 0.3)
    assert_selector "#filter-fold-panel[data-open]"
  end

  def place = page.evaluate_script("document.cookie.match(/near_me=([^;]*)/)?.[1] || ''")

  test "the switch asks where the person is, lists the nearest first and keeps the drawer open; off forgets it" do
    located("granted")
    assert_equal "", place, "asked before the switch"
    open_filters

    find("#filter-fold-panel [data-near-me-target=switch]").click

    assert_selector "[data-chip]", text: "Within 100 km", visible: :all
    assert_selector "#filter-fold-panel[data-open] select[name=near]"
    assert_equal ["Lisboa Cup", "Setúbal Cup"], names
    assert_equal "38.72_-9.14", place
    assert_equal "near", find("select[name=sort]").value
    assert_no_match(/38\.|9\.1/, page.current_url)

    find("#filter-fold-panel [data-near-me-target=switch]").click

    assert_no_selector "[data-chip]", visible: :all
    assert_selector "[data-upcoming-event]", text: "Porto Cup", visible: :all
    assert_equal "", place
    assert_no_selector "select[name=near]"
    assert_equal "date", find("select[name=sort]").value
  end

  test "another distance and the chip" do
    located("granted")
    open_filters
    find("#filter-fold-panel [data-near-me-target=switch]").click
    assert_selector "[data-chip]", text: "Within 100 km", visible: :all

    page.execute_script(<<~JS)
      const far = document.querySelector("select[name=near]"); far.value = "any"; far.dispatchEvent(new Event("change", { bubbles: true }));
    JS
    assert_selector "[data-chip]", text: "Any distance", visible: :all
    assert_equal ["Lisboa Cup", "Setúbal Cup", "Porto Cup"], names

    find("[data-filter-fold-close]").click
    find("[data-chip] a").click
    assert_no_selector "[data-chip]"
    assert_no_match(/near/, page.current_url)
    assert_equal "", place, "the chip forgets the place too"
  end

  # The browser answers only when the test says so.
  def slow_browser
    page.execute_script(<<~JS)
      navigator.geolocation.getCurrentPosition = (found) => { window.answer = () => found({ coords: { latitude: 38.7223, longitude: -9.1393 } }); };
    JS
  end

  def press_switch = find("#filter-fold-panel [data-near-me-target=switch]").click

  test "another filter picked while the browser is looking keeps both" do
    located("granted")
    open_filters
    slow_browser
    press_switch
    page.execute_script(<<~JS)
      const players = document.querySelector("select[name=sort]"); players.value = "name"; players.dispatchEvent(new Event("change", { bubbles: true }));
    JS
    assert_current_path(/sort=name/)
    assert_selector "[data-near-me-target=help]", text: "Finding where you are"
    assert_selector "#filter-fold-panel [data-near-me-target=switch]:checked"

    page.execute_script("answer()")

    assert_selector "[data-chip]", text: "Within 100 km", visible: :all
    assert_equal ["Lisboa Cup", "Setúbal Cup"], names
  end

  def pick(name, value)
    page.execute_script(<<~JS)
      { const field = document.querySelector("select[name=#{name}]"); field.value = "#{value}"; field.dispatchEvent(new Event("change", { bubbles: true })); }
    JS
  end

  test "Distance picked in Sort by stands when another filter is answered first" do
    located("granted")
    visit events_path(sort: "name")
    open_filters
    slow_browser
    pick("sort", "near")
    pick("kind", "tournaments")
    assert_selector "[data-chip]", text: "Tournaments", visible: :all
    assert_match(/sort=name/, page.current_url)

    page.execute_script("answer()")

    assert_selector "[data-chip]", text: "Any distance", visible: :all
    assert_equal ["Lisboa Cup", "Setúbal Cup", "Porto Cup"], names
  end

  test "Past pressed before the near list was answered keeps near me" do
    located("granted")
    open_filters
    slow_browser
    press_switch
    urls = page.evaluate_async_script(<<~JS)
      const done = arguments[0], seen = [];
      const caught = (event) => { seen.push(event.detail.url); event.preventDefault(); };
      document.addEventListener("turbo:before-visit", caught);
      answer();
      setTimeout(() => {
        document.querySelector("form[data-filter-bar] a[href*='filter=past']").click();
        document.removeEventListener("turbo:before-visit", caught);
        done(seen);
      }, 100);
    JS

    assert_equal 2, urls.size
    assert_match(/near=100/, urls.last)
    assert_match(/filter=past/, urls.last)
  end

  test "turned off while the browser is looking: nothing is kept, and it can be turned on again" do
    located("granted")
    open_filters
    slow_browser
    press_switch
    press_switch
    assert_selector "[data-near-me-target=help]", text: "only used for these lists"

    page.execute_script("answer()")
    assert_equal "", place
    assert_no_match(/near=/, page.current_url)

    press_switch
    page.execute_script("answer()")
    assert_selector "[data-chip]", text: "Within 100 km", visible: :all
  end

  test "sorting by distance with a no from the browser goes back to the order the list is in" do
    located("denied")
    visit events_path(sort: "name")
    open_filters
    page.execute_script(<<~JS)
      const sort = document.querySelector("select[name=sort]"); sort.value = "near"; sort.dispatchEvent(new Event("change", { bubbles: true }));
    JS

    assert_selector "[data-near-me-target=help][data-problem]"
    assert_equal "name", find("select[name=sort]").value
  end

  test "the list view never cuts the distance, in three languages" do
    located("granted")
    page.execute_script("document.cookie = 'near_me=38.72_-9.14; Path=/'")
    [360, 390, 1000, 1440].product(%w[en pt es]).each do |width, locale|
      use_phone_viewport(width: width, height: 800)
      visit events_path(near: "50", view: "list", locale: locale)
      assert_selector "[data-event-row] [data-near-km]"
      cut = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-event-row] [data-near-km]")].filter((e) => { const line = e.parentElement.getBoundingClientRect(), km = e.getBoundingClientRect(); return km.width === 0 || km.right > line.right + 1 || km.bottom > line.bottom + 1; }).length
      JS
      assert_equal 0, cut, "#{locale} at #{width}"
    end
  end

  test "sorting by distance turns it on, at any distance" do
    located("granted")
    open_filters
    page.execute_script(<<~JS)
      const sort = document.querySelector("select[name=sort]"); sort.value = "near"; sort.dispatchEvent(new Event("change", { bubbles: true }));
    JS

    assert_selector "[data-chip]", text: "Any distance", visible: :all
    assert_equal ["Lisboa Cup", "Setúbal Cup", "Porto Cup"], names
    assert_selector "#filter-fold-panel [data-near-me-target=switch]:checked"
  end

  test "a no from the browser leaves the list as it was and says what to do" do
    located("denied")
    open_filters

    find("#filter-fold-panel [data-near-me-target=switch]").click

    assert_selector "[data-near-me-target=help][data-problem]", text: "Location is blocked in this browser"
    assert_no_selector "#filter-fold-panel [data-near-me-target=switch]:checked"
    assert_no_selector "select[name=near]"
    assert_no_match(/near=/, page.current_url)
  end

  test "a kept link asks again by itself only when the browser already said yes" do
    located("granted")
    visit events_path(near: "50", sort: "near")
    assert_selector "[data-chip]", text: "Within 50 km"
    assert_equal ["Lisboa Cup", "Setúbal Cup"], names

    page.execute_script("document.cookie = 'near_me=; Path=/; Max-Age=0'")
    browser.execute_cdp("Browser.setPermission", permission: { name: "geolocation" }, setting: "prompt",
                                                 origin: page.evaluate_script("location.origin"))
    visit events_path(near: "50", sort: "near")
    assert_selector "[data-upcoming-event]", text: "Porto Cup"
    assert_no_selector "[data-chip]"
  end

  test "organizers and circuits on a phone, with nothing past the screen" do
    event_organizers(:standard_organizer).user.update!(handle: "near-organizer",
                                                       name: "A Long Name From Vila Nova de Gaia")
    circuit = Circuit.create!(name: "Setúbal Series", event_organizer: event_organizers(:standard_organizer))
    Tournament.find_by!(name: "Setúbal Cup").update!(circuit: circuit)
    located("granted")
    [[360, 740], [844, 390]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      { organizers_path => "[data-organizer]", circuits_path => ".circuit-card" }.each do |path, card|
        visit path
        open_filters
        find("#filter-fold-panel [data-near-me-target=switch]").click

        assert_selector "#{card} [data-near-km]", text: /km away/, visible: :all
        cut = page.evaluate_script(<<~JS)
          [...document.querySelectorAll("#filter-fold-panel :is(label, select, p, button)")].some((e) => e.getBoundingClientRect().right > innerWidth)
          || [...document.querySelectorAll("#{card} [data-near-km]")].some((e) => e.getBoundingClientRect().right > e.parentElement.getBoundingClientRect().right + 1)
        JS
        assert_not cut, "#{path} at #{width}"
      end
    end
  end
end
