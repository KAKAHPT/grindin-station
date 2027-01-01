# frozen_string_literal: true

require "application_system_test_case"

class LandingTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  test "the landing renders and logs no console error" do
    page.driver.browser.logs.get(:browser) # drain what earlier tests in this browser logged
    visit root_path

    assert_selector "h1", text: "No one sits"
    within("[data-home-section=pairings]") { assert_text "Points first" }

    errors = page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }.map(&:message)
    assert_empty errors, "console errors on the landing"
  end

  # The films never make a sound on the site, and a film only plays while it is on screen.
  test "a film plays muted while it is on screen and stops when scrolled away" do
    visit root_path

    page.execute_script("document.querySelector('video[data-home-film=tour]').scrollIntoView({ block: 'center' })")
    assert_eventually { !film(:tour)["paused"] }
    assert film(:tour)["muted"]

    page.execute_script("document.querySelector('[data-home-section=pairings]').scrollIntoView({ block: 'end' })")
    assert_eventually { film(:tour)["paused"] }
  end

  test "a tap on a tour chapter moves the film there and lights that chapter" do
    visit root_path
    page.execute_script("document.querySelector('[data-home-section=tour]').scrollIntoView({ block: 'center' })")

    within("[data-home-section=tour]") do
      assert_selector "[data-chapter=site].on"
      find("[data-chapter=judges] button").click
      assert_selector "[data-chapter=judges].on"
      assert_selector "[data-chapter].on", count: 1
    end
    assert_operator page.evaluate_script("document.querySelector('video[data-home-film=tour]').currentTime"), :>=, 62
  end

  # The button's cut corners hide the browser's own focus ring, so its edge thickens instead.
  test "the way to organize stands at the left on a computer, over the other two on a phone, and shows the focus" do
    page.current_window.resize_to(1440, 960)
    visit root_path
    mine, events = buttons
    assert_equal mine["top"].round, events["top"].round
    assert_operator mine["right"], :<, events["left"]
    edge = "getComputedStyle(document.querySelector('[data-home-organize]'), '::before').top"
    assert_equal "2px", page.evaluate_script(edge)
    page.driver.browser.action.send_keys(:tab).perform
    page.execute_script("document.querySelector('[data-home-organize]').focus()")
    assert_equal "4px", page.evaluate_script(edge)

    [[390, "pt"], [360, "es"], [344, "en"]].each do |width, locale|
      use_phone_viewport(width: width, height: 844)
      visit root_path(locale: locale)
      mine, events, discord = buttons
      assert_equal [mine["left"], mine["right"]], [events["left"], events["right"]]
      assert_operator mine["bottom"], :<, events["top"]
      assert_in_delta events["top"] - mine["bottom"], discord["top"] - events["bottom"], 1
    end
  end

  test "the tour film is as big as the Stream Kit's on a computer, with its chapters at the left" do
    page.current_window.resize_to(1440, 960)
    visit root_path

    tour, kit, chapter = page.evaluate_script(<<~JS)
      ["video[data-home-film=tour]", ".hc-film-kit video", "[data-chapter]"].map((name) => {
        const box = document.querySelector(name).getBoundingClientRect(); return [box.left, box.right, box.height].map(Math.round) })
    JS
    assert_equal kit, tour
    assert_operator chapter[1], :<, tour[0]
  end

  test "in full screen the whole film shows on a screen wider than the film" do
    use_phone_viewport(width: 844, height: 390)
    visit root_path
    page.execute_script("document.querySelector('[data-home-section=tour]').scrollIntoView({ block: 'center' })")
    find(".hc-full").click
    assert_eventually do
      page.evaluate_script(<<~JS)
        (() => { const film = document.querySelector("video[data-home-film=tour]").getBoundingClientRect()
                 return document.fullscreenElement !== null && film.height <= innerHeight + 1 })()
      JS
    end
  end

  test "the tour film fills the screen and closes again" do
    visit root_path
    page.execute_script("document.querySelector('[data-home-section=tour]').scrollIntoView({ block: 'center' })")

    assert_selector ".hc-full", exact_text: "Full screen"
    find(".hc-full").click
    assert_eventually { page.evaluate_script("document.fullscreenElement?.matches('.hc-film-tour') === true") }
    assert_selector ".hc-full", exact_text: "Close"
    find(".hc-full").click
    assert_eventually { page.evaluate_script("document.fullscreenElement === null") }
    assert_selector ".hc-full", exact_text: "Full screen"
  end

  # A film that waits for a tap has the player's own controls, with their own full screen.
  test "a film with the player's controls has no full screen button over it" do
    visit root_path
    assert_button "Full screen"
    page.execute_script("document.querySelector('video[data-home-film=tour]').controls = true")
    assert_no_button "Full screen"
  end

  test "the signed-in notice beside the account menu leaves on its own" do
    sign_in_as users(:organizer_user)

    assert_selector "#notices [data-flash=notice][data-controller=flash][data-flash-after-value='4000']"
    assert_no_selector "[data-flash=notice]", wait: 7
  end

  test "the pairings have no box of their own nor inside, on a phone and on a computer" do
    [[390, 844], [1280, 900]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit root_path
      looks = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-home-section=pairings], [data-home-section=pairings] :is(div, p, ol, li)")]
          .map((part) => { const own = getComputedStyle(part); return [own.backgroundColor, own.backgroundImage, own.boxShadow] })
      JS
      assert_equal [["rgba(0, 0, 0, 0)", "none", "none"]], looks.uniq
      assert_equal width, page.evaluate_script("document.documentElement.scrollWidth")
    end
  end

  private

  def buttons
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-home-section=events] a")].map((link) => link.getBoundingClientRect().toJSON())
    JS
  end

  def film(name)
    page.evaluate_script("(() => { const v = document.querySelector('video[data-home-film=#{name}]'); " \
                         "return { muted: v.muted, paused: v.paused } })()")
  end

  def assert_eventually(seconds = 5)
    deadline = Time.current + seconds
    sleep 0.1 until yield || Time.current > deadline
    assert yield, "never became true"
  end
end
