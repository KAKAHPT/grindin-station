# frozen_string_literal: true

require "application_system_test_case"

# On a computer the featured events on /events are a row of tilted boxes (owner, 2026-12-07). While they all fit the
# screen they stand still, spaced out, and take turns facing the visitor; when they no longer fit they pass slowly
# from right to left. A box under the mouse faces the visitor and the row waits. Phones keep the sideways strip.
class FeaturedRowTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  def feature(count)
    Array.new(count) do |index|
      starts = (index + 1).days.from_now.change(hour: 10)
      event = Tournament.create!(name: "Star #{index}", event_organizer: event_organizers(:standard_organizer),
                                 state: :draft, start_time: starts, end_time: starts + 1.day,
                                 address: "Rua Um, Porto", swiss_rounds_count: 5, top_cut_size: 16)
      event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
      event
    end
  end

  test "a few featured events stand still, spaced out, and take turns facing the visitor" do
    events = feature(3)
    visit events_path
    assert_selector "[data-feat-row].still [data-feat-card]", count: 3
    assert_no_selector "[data-feat-row] [data-feat-clone]", visible: :all

    row = row_state
    assert_equal 1, row["tops"].uniq.size, "the boxes are not in one row"
    assert_operator row["gaps"].min, :>=, 24, "the boxes are not spaced out"
    assert row["inside"], "a box is outside the row"

    card = find("[data-feat-card='#{events[0].slug}']")
    assert_equal play_event_path(events[0].slug), URI(card[:href]).path
    ["Star 0", "Porto", "5 Swiss rounds", "Top 16", I18n.t("landing.upcoming.view")].each do |text|
      assert_includes card.text(:all), text
    end

    first = wait_for("no box faces the visitor") { facing.first }
    wait_for("the next box never faces the visitor") { (facing - [first]).first }
  end

  test "a box under the mouse faces the visitor and the others wait" do
    events = feature(3)
    visit events_path
    card = find("[data-feat-card='#{events[2].slug}']")
    card.hover
    sleep 4.5
    assert_empty facing, "a box took its turn while the mouse was on the row"
    assert_equal "none", page.evaluate_script("getComputedStyle(arguments[0]).filter", card)
  end

  test "more featured events than fit pass slowly from right to left, and wait under the mouse" do
    feature(6)
    visit events_path
    assert_selector "[data-feat-row].run"
    assert_selector "[data-feat-row] [data-feat-card]", count: 12, visible: :all
    assert_selector "[data-feat-row] [data-feat-clone][aria-hidden=true][tabindex='-1']", count: 6, visible: :all

    before = track_left
    sleep 1
    assert_operator track_left, :<, before, "the row does not move to the left"

    find("[data-feat-row]").hover
    assert_equal "paused", page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-feat-track]')).animationPlayState"
    )
  end

  # Owner, 2026-12-07: the filters and the search refresh the page in place; the row must not be rebuilt or stop.
  test "the search and the filters leave the row as it is" do
    feature(3)
    visit events_path
    assert_selector "[data-feat-row].still"
    page.execute_script("document.querySelector('[data-feat-row]').__mine = true")

    find("form[data-filter-bar] input[type=search]").fill_in with: "Star"
    assert_current_path(/q=Star/)
    assert_row_kept "the search"

    find("[data-filter-fold-toggle]").click
    assert_selector ".filter-fold-panel[data-open]"
    find("form[data-filter-bar] select[name=sort] option:last-child").select_option
    assert_current_path(/sort=/)
    assert_selector ".filter-fold-panel[data-open]"
    assert_row_kept "a filter"
    # Close once the sort's refresh has landed, click Past once the drawer is gone (CI: its select took the click).
    assert_selector "[data-list-filter] a[href*='sort=']"
    find("[data-filter-fold-close]").click
    assert_no_selector "form[data-filter-bar] select", visible: :visible

    find("[data-list-filter] a:not(.seg-on)").click
    assert_current_path(/filter=past/)
    assert_row_kept "Upcoming · Past"
    wait_for("the boxes stopped taking turns after the filters") { facing.first }
  end

  private

  def assert_row_kept(what)
    assert_selector "[data-feat-row].still [data-feat-card]", count: 3
    assert page.evaluate_script("document.querySelector('[data-feat-row]').__mine === true"), "#{what} rebuilt the row"
  end

  def facing
    page.evaluate_script("[...document.querySelectorAll('[data-feat-card].on')].map((card) => card.dataset.featCard)")
  end

  def track_left
    page.evaluate_script("document.querySelector('[data-feat-card]').getBoundingClientRect().left")
  end

  def row_state
    page.evaluate_script(<<~JS)
      (() => {
        const row = document.querySelector("[data-feat-row]").getBoundingClientRect();
        const cards = [...document.querySelectorAll("[data-feat-card]")];
        const lefts = cards.map((card) => card.offsetLeft);
        return { tops: cards.map((card) => card.offsetTop),
                 gaps: lefts.slice(1).map((left, k) => left - lefts[k] - cards[k].offsetWidth),
                 inside: lefts.every((left, k) => left >= 0 && left + cards[k].offsetWidth <= row.width) };
      })()
    JS
  end

  def wait_for(message, timeout: 8)
    deadline = Time.current + timeout
    sleep 0.1 until (value = yield) || Time.current > deadline
    assert value, message
    value
  end
end
