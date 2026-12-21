# frozen_string_literal: true

require "application_system_test_case"

# The Road to Euro page on every screen (owner, 2026-12-16): the logo 290 px beside the text on a computer, 190 px over
# it on a phone, nothing sideways, flags with no ring, only the head's logo moving (and still with reduced motion).
class RoadPageTest < ApplicationSystemTestCase
  setup do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    event.update_columns(road_ticket_count: 2, start_time: 2.days.ago, end_time: 2.days.ago + 8.hours, country: "PT") # rubocop:disable Rails/SkipsModelValidations
    event.event_participants.order(:id).each_with_index do |entry, i|
      entry.update_column(:final_position, i + 1) # rubocop:disable Rails/SkipsModelValidations
    end
    winner = event.event_participants.find_by(final_position: 1)
    winner.update_columns(commander: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations
    winner.player.user.update!(country: "PT")
    event.road_tickets.create!(event_participant: winner, number: 1)
    upcoming = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                       state: :registration_open)
    upcoming.update_columns(road_ticket_count: 3, start_time: 4.days.from_now, end_time: 4.days.from_now + 8.hours, # rubocop:disable Rails/SkipsModelValidations
                            country: "ES")
  end

  teardown { page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: []) }

  # Owner on a phone, 2026-12-21: a site admin's Take off the Road had a red dot before the word; only the word now.
  test "Take off the Road has no dot" do
    use_phone_viewport(width: 390)
    sign_in_as(users(:admin_user))
    visit road_path
    dot = page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-road-take-off]'), '::before').content"
    )
    assert_includes ["none", "normal"], dot
  end

  test "on a computer the logo stands 290 px beside the title" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit road_path
    head = boxes
    assert_in_delta 290, head["logo"]["width"], 1
    assert_operator head["logo"]["right"], :<=, head["title"]["left"]
    assert_no_sideways
  end

  [390, 360].each do |width|
    test "at #{width} px the logo is 190 px over the title and nothing scrolls sideways" do
      use_phone_viewport(width: width)
      visit road_path(show: "played")
      head = boxes
      assert_in_delta 190, head["logo"]["width"], 1
      assert_operator head["logo"]["bottom"], :<=, head["title"]["top"]
      assert_no_sideways
      visit road_path(tab: "qualified")
      assert_selector "[data-road-qualified]"
      assert_no_sideways
    end
  end

  test "flags have no ring" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit road_path(show: "played")
    assert_selector ".rd-flag"
    looks = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".rd-flag")].map((flag) => {
        const style = getComputedStyle(flag);
        return [style.boxShadow, style.borderTopStyle, style.outlineStyle];
      })
    JS
    looks.each { |shadow, border, outline| assert_equal ["none", "none", "none"], [shadow, border, outline] }
  end

  test "only the head's logo moves, and it stands still with reduced motion" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit road_path(show: "played")
    assert_equal "rd-float", page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-road-float]')).animationName"
    )
    assert_empty moving_outside_logo

    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia",
                                    features: [{ name: "prefers-reduced-motion", value: "reduce" }])
    visit road_path(show: "played")
    assert_empty page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-road-page] *")]
        .filter((el) => ["", "::before", "::after"].some((part) =>
          getComputedStyle(el, part || null).animationName !== "none")).map((el) => el.className)
    JS
  end

  private

  def boxes
    page.evaluate_script(<<~JS)
      (() => {
        const box = (el) => el.getBoundingClientRect().toJSON();
        return { logo: box(document.querySelector("[data-road-logo] img")),
                 title: box(document.querySelector("[data-road-head] h1")) };
      })()
    JS
  end

  def assert_no_sideways
    widths = page.evaluate_script("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
    assert_operator widths[0], :<=, widths[1], "the page scrolls sideways: #{widths.inspect}"
  end

  # Elements of the page (or their ::before / ::after) with an animation, other than the head logo's own pieces. The
  # top bar's mark turns on every page and is not the Road's.
  def moving_outside_logo
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-road-page] *")].filter((el) => !el.closest("[data-road-logo]"))
        .filter((el) => ["", "::before", "::after"].some((part) =>
          getComputedStyle(el, part || null).animationName !== "none"))
        .map((el) => `${el.tagName}.${el.className}`)
    JS
  end
end
