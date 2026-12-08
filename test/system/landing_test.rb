# frozen_string_literal: true

require "application_system_test_case"

class LandingTest < ApplicationSystemTestCase
  test "the landing renders, joins the organizers' list in place and logs no console error" do
    page.driver.browser.logs.get(:browser) # drain what earlier tests in this browser logged
    visit root_path

    assert_selector "h1", text: "No one sits"
    within("#about") { assert_text "Points first" }

    within("[data-organizers-box]") do
      find("summary").click
      fill_in "waitlist_signup_name", with: "Ana"
      fill_in "waitlist_signup_email", with: "ana@example.com"
      click_on "Join"
      assert_text "You're on the list"
    end
    assert_current_path root_path
    assert WaitlistSignup.exists?(email: "ana@example.com")

    errors = page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }.map(&:message)
    assert_empty errors, "console errors on the landing"
  end

  test "the spotlight moves to the event of a picked thumbnail and counts down to its start" do
    organizer = event_organizers(:standard_organizer)
    stars =
      Array.new(2) do |index|
        event = Tournament.create!(name: "Star #{index}", event_organizer: organizer, state: :draft,
                                   start_time: (index + 2).days.from_now, end_time: (index + 3).days.from_now)
        event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
        event
      end
    visit root_path

    assert_selector "[data-featured-event='#{stars.first.slug}']", visible: :visible
    assert_selector "[data-featured-event='#{stars.last.slug}']", visible: :hidden
    find(".hc-thumbs button[data-index='1']").click

    assert_selector "[data-featured-event='#{stars.last.slug}']", visible: :visible
    assert_selector "[data-featured-event='#{stars.first.slug}']", visible: :hidden
    within("[data-featured-event='#{stars.last.slug}']") { assert_selector "[data-unit=days]", text: /\A0[23]\z/ }
  end

  test "Random draw swaps the seat proof to the random seats and Grindin brings it back" do
    six = JSON.parse(Rails.root.join("config/seat_fairness.json").read).dig("rounds", "6")
    visit root_path

    within(".hc-proof") do
      click_on "Random draw"
      assert_selector "[data-seat-row='6'] b", text: "#{six['random']['fair_rate']}%"
      assert_selector ".hc-big span", text: six["random"]["fair_rate"].to_s
      click_on "Grindin"
      assert_selector "[data-seat-row='6'] b", text: "#{six['fair']['fair_rate']}%"
    end
  end

  test "on a phone the landing never scrolls sideways" do
    use_phone_viewport
    visit root_path

    assert_selector "h1", text: "No one sits"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end

  # Owner, 2026-12-08: the timeline's line ran over the step numbers.
  test "the how-it-works line passes under the step numbers" do
    visit root_path
    # Shown at once: while a step slides in, its own layer is drawn over the line and hides the fault.
    page.execute_script(<<~JS)
      document.querySelectorAll(".hc-ti").forEach((item) => { item.style.transition = "none"; item.classList.add("in") })
    JS

    on_top = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".hc-ti-dot")].map((dot) => {
        dot.scrollIntoView({ block: "center" })
        const box = dot.getBoundingClientRect()
        return dot.contains(document.elementFromPoint(box.left + box.width / 2, box.top + 2))
      })
    JS
    assert_equal [true] * 4, on_top
  end

  # Owner, 2026-12-08: the opened organizers' form was the dark landing card inside the white box.
  test "the opened organizers' form is light grey with white fields, also on a phone, with room under it" do
    [nil, :phone].each do |screen|
      use_phone_viewport if screen
      visit root_path
      find("[data-organizers-box] summary").click

      colours = page.evaluate_script(<<~JS)
        (() => {
          const box = document.querySelector("[data-organizers-box] .lp-wl")
          const field = box.querySelector("input[type=email]")
          const card = document.querySelector(".hc-join-in")
          return [ getComputedStyle(box).backgroundColor, getComputedStyle(field).backgroundColor,
                   getComputedStyle(field).color, card.getBoundingClientRect().bottom - box.getBoundingClientRect().bottom ]
        })()
      JS
      assert_equal ["rgb(227, 230, 234)", "rgb(255, 255, 255)", "rgb(22, 24, 27)"], colours.first(3), screen.inspect
      assert_operator colours.last, :>=, 20, screen.inspect
    end
  end

  test "on a phone every how-it-works step reads from the left" do
    use_phone_viewport
    visit root_path

    aligns = page.evaluate_script(
      "[...document.querySelectorAll('.hc-ti-txt')].map((text) => getComputedStyle(text).textAlign)"
    )
    assert_equal ["left"] * 4, aligns
  end

  test "the signed-in notice beside the account menu leaves on its own" do
    sign_in_as users(:organizer_user)

    assert_selector "[data-toasts] [data-flash=notice][data-controller=flash][data-flash-after-value='2000']"
    assert_no_selector "[data-flash=notice]", wait: 5
  end
end
