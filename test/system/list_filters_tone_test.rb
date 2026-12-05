# frozen_string_literal: true

require "application_system_test_case"

# The filters at the top of the lists and the circuit cards wear the event tickets' lighter greys (owner, 2026-12-05).
class ListFiltersToneTest < ApplicationSystemTestCase
  TICKET = "rgb(63, 69, 77)"
  FLOATING = ["[data-filter-bar] label", "[data-filter-bar] select", "[data-filter-bar] .seg", "[data-view-switch]",
              ".lp-feat-mini"].freeze

  # The largest blur in the element's box-shadow, in px: the filters and cards float over the page (owner, 2026-12-05).
  def shadow_blur(selector)
    shadow = page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).boxShadow")
    shadow.scan(/rgba?\([^)]*\)\s+(-?[\d.]+)px\s+(-?[\d.]+)px\s+([\d.]+)px/).map { |_, _, blur| blur.to_f }.max.to_f
  end

  def background(selector)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).backgroundColor")
  end

  test "the events filters are as light as the tickets" do
    event = Tournament.create!(name: "Star", event_organizer: event_organizers(:standard_organizer), state: :draft,
                               start_time: 1.day.from_now, end_time: 2.days.from_now)
    event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
    visit events_path
    assert_selector ".lp-feat-mini"
    assert_selector "[data-filter-bar]"

    assert_equal TICKET, background("[data-filter-bar] label"), "search field"
    assert_equal TICKET, background("[data-filter-bar] select"), "menus"
    assert_equal TICKET, background("[data-filter-bar] .seg"), "year switch"
    assert_equal TICKET, background("[data-view-switch]"), "Grid · List switch"
    FLOATING.each do |part|
      assert_operator shadow_blur(part), :>=, 16, "#{part} does not float"
    end
  end

  test "the circuits filters and cards are as light as the tickets" do
    visit circuits_path
    assert_selector ".circuit-card"

    assert_equal TICKET, background("[data-filter-bar] label"), "search field"
    assert_equal TICKET, background(".circuit-card"), "circuit card"
    assert_operator shadow_blur(".circuit-card"), :>=, 30, "the circuit card does not float"
  end
end
