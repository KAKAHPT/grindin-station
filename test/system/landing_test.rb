# frozen_string_literal: true

require "application_system_test_case"

class LandingTest < ApplicationSystemTestCase
  test "the landing renders, joins the organizers' list in place and logs no console error" do
    page.driver.browser.logs.get(:browser) # drain what earlier tests in this browser logged
    visit root_path

    assert_selector "h1", text: "No one sits"
    within("[data-home-section=pairings]") { assert_text "Points first" }

    within("[data-organizers-box]") do
      fill_in "waitlist_signup_name", with: "Ana"
      fill_in "waitlist_signup_email", with: "ana@example.com"
      select "Store", from: "waitlist_signup_kind"
      select "3–5", from: "waitlist_signup_events_per_month"
      select "16–32", from: "waitlist_signup_players_per_event"
      fill_in "waitlist_signup_description", with: "Store in Lisbon, cEDH on Fridays, about 24 players each time."
      click_on "Join"
      assert_text "You're on the list"
    end
    assert_current_path root_path
    assert WaitlistSignup.exists?(email: "ana@example.com", kind: "store", events_per_month: "3_5")

    errors = page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }.map(&:message)
    assert_empty errors, "console errors on the landing"
  end

  # Owner, 2026-12-14: the films never make a sound on the site, and a film only plays while it is on screen.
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

  # Owner, 2026-12-14: the organizers' part was too white; dark, with the title and the button in orange. Since
  # 2026-12-24 the form has no box of its own and its fields are glass on the card.
  test "the organizers' part is dark with an orange title, dark fields with white letters, also on a phone" do
    [nil, :phone].each do |screen|
      use_phone_viewport if screen
      visit root_path

      colours = page.evaluate_script(<<~JS)
        (() => {
          const card = document.querySelector("[data-organizers-box] .hc-org-in")
          const title = document.querySelector("[data-organizers-box] h2")
          const field = card.querySelector("input[type=email]")
          const button = card.querySelector("input[type=submit]")
          const box = getComputedStyle(card.querySelector("#waitlist"))
          const lum = (c) => { const [r, g, b] = c.match(/\\d+/g).map(Number); return (r + g + b) / 3 }
          return { card: lum(getComputedStyle(card).backgroundColor), title: getComputedStyle(title).color,
                   field: getComputedStyle(field).backgroundColor, text: getComputedStyle(field).color,
                   box: [box.backgroundColor, box.borderTopWidth, box.paddingLeft],
                   button: getComputedStyle(button).backgroundColor }
        })()
      JS
      assert_operator colours["card"], :<, 70, screen.inspect
      assert_equal "rgb(251, 146, 60)", colours["title"], screen.inspect
      assert_equal "rgba(255, 255, 255, 0.06)", colours["field"], screen.inspect
      assert_equal ["rgba(0, 0, 0, 0)", "0px", "0px"], colours["box"], screen.inspect
      assert_equal "rgb(255, 255, 255)", colours["text"], screen.inspect
      assert_equal "rgb(251, 146, 60)", colours["button"], screen.inspect
    end
  end

  test "the signed-in notice beside the account menu leaves on its own" do
    sign_in_as users(:organizer_user)

    assert_selector "[data-toasts] [data-flash=notice][data-controller=flash][data-flash-after-value='2000']"
    assert_no_selector "[data-flash=notice]", wait: 5
  end

  private

  def film(name)
    page.evaluate_script("(() => { const v = document.querySelector('video[data-home-film=#{name}]'); " \
                         "return { muted: v.muted, paused: v.paused } })()")
  end

  def assert_eventually(seconds = 5)
    deadline = Time.current + seconds
    sleep 0.1 until yield || Time.current > deadline
    assert yield, "never became true"
  end

  # Owner, 2026-12-23: this part had not taken the glass look; one glass card, its rules and figures in lines, no boxes.
  test "the pairings section is one glass card with no boxes inside, on a phone and on a computer" do
    [[390, 844], [1280, 900]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit root_path
      card, blur, inner = page.evaluate_script(<<~JS)
        (() => { const box = document.querySelector("[data-home-section=pairings] .hc-pair-box"), style = getComputedStyle(box);
                 return [style.backgroundColor, style.backdropFilter,
                         [...box.querySelectorAll("[data-rule], .hc-figs")].map((part) => {
                           const own = getComputedStyle(part); return [own.backgroundColor, own.backgroundImage, own.boxShadow] })] })()
      JS
      assert_equal "rgba(30, 34, 39, 0.82)", card
      assert_equal "blur(10px)", blur
      assert_equal [["rgba(0, 0, 0, 0)", "none", "none"]], inner.uniq
      assert_equal width, page.evaluate_script("document.documentElement.scrollWidth")
    end
  end
end
