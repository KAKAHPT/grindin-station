# frozen_string_literal: true

require "application_system_test_case"

# The Road page's switches change the page in place (owner on staging, 2026-12-16): going from Events to Qualified
# made the floating logo jump back to the start of its float and the footer jump. The head stays the same element
# (the logo keeps floating), the page stays where it was, and under the tabs there is always at least a screen before
# the footer, so it is never in sight when a tab is clicked.
class RoadTabsStillTest < ApplicationSystemTestCase
  setup do
    travel_to Time.zone.local(2026, 12, 16, 12, 0)
    played = qualifier("Lisbon cEDH Open", -4, :finished, "PT")
    played.event_participants.order(:final_position).first(2).each_with_index do |entry, n|
      entry.player.user&.update!(country: "PT")
      played.road_tickets.create!(event_participant: entry, number: n + 1)
    end
    qualifier("Porto cEDH Series", 4, :registration_open, "PT")
    qualifier("Milano cEDH Showdown", 24, :registration_open, "IT")
  end

  [[1440, 900], [390, 844]].each do |width, height|
    test "at #{width} px the tabs keep the logo floating and the footer out of sight" do
      page.driver.browser.manage.window.resize_to(width, height)
      visit road_path
      assert_selector "[data-road-events=upcoming]"
      keep_logo
      bar_to_top

      find("[data-road-tabs] a", text: "Qualified").click
      assert_selector "[data-road-qualified]"
      assert_kept

      find("[data-road-tabs] a", text: "Events").click
      assert_selector "[data-road-events=upcoming]"
      assert_kept
    end
  end

  test "Upcoming · Played and the country keep the logo floating too" do
    visit road_path
    assert_selector "[data-road-events=upcoming]"
    keep_logo
    bar_to_top

    within("[data-road-show]") { click_on "Played" }
    assert_selector "[data-road-events=played]"
    assert_kept

    find("[data-road-country] select").select("Italy (1)")
    assert_selector "[data-road-country] option[selected][value='IT']"
    assert_kept
    assert_current_path(/country=IT/)
  end

  private

  def keep_logo
    page.execute_script("window.roadLogo = document.querySelector('.rd-float')")
  end

  # The tab bar just under the top bar: the most the page can show under it.
  def bar_to_top
    page.execute_script(<<~JS)
      window.scrollTo(0, document.querySelector(".rd-bar").getBoundingClientRect().top + scrollY - 90)
    JS
    @scroll = page.evaluate_script("Math.round(scrollY)")
  end

  def assert_kept
    assert page.evaluate_script("document.querySelector('.rd-float') === window.roadLogo"), "the logo was drawn again"
    assert_in_delta @scroll, page.evaluate_script("Math.round(scrollY)"), 1, "the page moved"
    footer = page.evaluate_script("Math.round(document.querySelector('footer').getBoundingClientRect().top)")
    assert_operator footer, :>=, page.evaluate_script("innerHeight"), "the footer is in sight"
  end

  def qualifier(name, days, state, country)
    event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer), state: state)
    start = days.days.from_now
    event.update_columns(name: name, road_ticket_count: 2, start_time: start, end_time: start + 8.hours, # rubocop:disable Rails/SkipsModelValidations
                         country: country)
    if state == :finished
      event.event_participants.order(:id).each_with_index { |entry, i| entry.update_column(:final_position, i + 1) } # rubocop:disable Rails/SkipsModelValidations
    end
    event
  end
end
