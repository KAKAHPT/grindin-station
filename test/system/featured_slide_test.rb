# frozen_string_literal: true

require "application_system_test_case"

# On a phone the featured events on /events sit in one row, one at a time, that the visitor swipes sideways and that
# moves on by itself every 10 seconds, back to the first after the last (owner, 2026-12-05).
class FeaturedSlideTest < ApplicationSystemTestCase
  setup do
    3.times do |index|
      starts = (index + 1).days.from_now
      event = Tournament.create!(name: "Star #{index}", event_organizer: event_organizers(:standard_organizer),
                                 state: :draft, start_time: starts, end_time: starts + 1.day)
      event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def track_state
    page.evaluate_script(<<~JS)
      (() => {
        const track = document.querySelector("[data-featured-strip] [data-autoslide-target='track']");
        const cards = [...track.children];
        return { overflow: getComputedStyle(track).overflowX, left: Math.round(track.scrollLeft), width: track.clientWidth,
                 scroll: track.scrollWidth, step: cards[1].offsetLeft - cards[0].offsetLeft,
                 tops: cards.map((c) => c.offsetTop), cardWidth: cards[0].offsetWidth };
      })()
    JS
  end

  def advance
    page.execute_script(<<~JS)
      const strip = document.querySelector("[data-featured-strip]");
      Stimulus.getControllerForElementAndIdentifier(strip, "autoslide").next();
    JS
  end

  test "on a phone the featured events slide sideways, one at a time, every 10 seconds" do
    use_phone_viewport
    visit events_path
    assert_selector "[data-featured-strip] .lp-feat-mini", count: 3
    assert_equal "10000", find("[data-featured-strip]")["data-autoslide-interval-value"]

    state = track_state
    assert_equal "auto", state["overflow"]
    assert_equal 1, state["tops"].uniq.size, "the featured events are not in one row"
    assert_operator state["cardWidth"], :>=, state["width"] - 2, "more than one featured event shows at a time"
    assert_equal 0, state["left"]

    advance
    assert wait_until { (state = track_state)["left"] >= state["step"] - 2 }, "it does not move on to the next one"

    advance
    assert wait_until { (state = track_state)["left"] >= state["scroll"] - state["width"] - 2 },
           "it does not reach the last"
    advance
    assert wait_until { track_state["left"].zero? }, "it does not go back to the first after the last"
  end

  test "on a computer the featured events stay as they are" do
    visit events_path
    assert_selector "[data-featured-strip] .lp-feat-mini", count: 3
    assert_equal "visible", track_state["overflow"]
  end

  private

  def wait_until(timeout: 6)
    deadline = Time.current + timeout
    sleep 0.1 until (value = yield) || Time.current > deadline
    value
  end
end
