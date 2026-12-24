# frozen_string_literal: true

require "application_system_test_case"

# The filters at the top of the lists and the circuit cards are the site's dark glass on every screen (owner,
# 2026-12-24): the search and the menus kept the old light grey on phones and tablets until then. Checked on a tablet
# and on a computer.
class ListFiltersToneTest < ApplicationSystemTestCase
  GLASS = "rgba(30, 34, 39, 0.82)"
  # The year and Grid · List switches sit flat with an inner hairline since the new look (2026-12-12).
  FLOATING = ["[data-filter-bar] label", "[data-filter-bar] select", ".feat-card"].freeze

  # The largest blur in the element's box-shadow, in px: the filters and cards float over the page (owner, 2026-12-05).
  def shadow_blur(selector)
    shadow = page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).boxShadow")
    shadow.scan(/rgba?\([^)]*\)\s+(-?[\d.]+)px\s+(-?[\d.]+)px\s+([\d.]+)px/).map { |_, _, blur| blur.to_f }.max.to_f
  end

  def background(selector)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).backgroundColor")
  end

  test "the events filters are glass on a tablet" do
    event = Tournament.create!(name: "Star", event_organizer: event_organizers(:standard_organizer), state: :draft,
                               start_time: 1.day.from_now, end_time: 2.days.from_now)
    event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
    page.current_window.resize_to(1024, 900)
    visit events_path
    assert_selector ".feat-card"
    assert_selector "[data-filter-bar]"

    assert_equal GLASS, background("[data-filter-bar] label"), "search field"
    assert_equal GLASS, background("[data-filter-bar] select"), "menus"
    assert_equal GLASS, background("[data-filter-bar] .seg"), "year switch"
    assert_equal GLASS, background("[data-view-switch]"), "Grid · List switch"
    FLOATING.each do |part|
      assert_operator shadow_blur(part), :>=, 16, "#{part} does not float"
    end
  ensure
    page.current_window.resize_to(1280, 960)
  end

  test "on a computer the search and the menus are glass" do
    visit circuits_path
    assert_selector "[data-filter-bar]"

    assert_equal GLASS, background("[data-filter-bar] label"), "search field"
    assert_equal GLASS, background(".fold-desk-panel select, [data-filter-bar] select"), "menus"
  end

  test "a featured box shows its event's banner faintly behind it" do
    event = Tournament.create!(name: "Star", event_organizer: event_organizers(:standard_organizer), state: :draft,
                               start_time: 1.day.from_now, end_time: 2.days.from_now)
    event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
    visit events_path

    art = page.evaluate_script(<<~JS)
      (() => {
        const art = document.querySelector(".feat-card [data-feat-art]");
        const style = getComputedStyle(art);
        return { arts: art.querySelectorAll("[data-auto-banner] img").length, opacity: Number(style.opacity),
                 width: art.offsetWidth, box: art.closest(".feat-card").offsetWidth };
      })()
    JS
    # Without a cover the box shows the automatic banner (owner, 2026-12-11), not one lone stock art.
    assert_equal AutoBannerHelper::ARTS, art["arts"]
    assert_operator art["opacity"], :>=, 0.3, "the banner cannot be seen"
    assert_operator art["width"], :>=, art["box"] - 2, "the banner does not fill the box"
  end

  # The cards wear the lists' glass since the owner's option B (2026-12-17), the filters since 2026-12-24.
  test "the circuits filters and cards are glass on a tablet" do
    page.current_window.resize_to(1024, 900)
    visit circuits_path
    assert_selector ".circuit-card"

    assert_equal GLASS, background("[data-filter-bar] label"), "search field"
    assert_equal "rgba(30, 34, 39, 0.82)", background(".circuit-card"), "circuit card"
    assert_operator shadow_blur(".circuit-card"), :>=, 30, "the circuit card does not float"
  ensure
    page.current_window.resize_to(1280, 960)
  end
end
