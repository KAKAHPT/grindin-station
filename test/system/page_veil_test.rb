# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-18, set by hand with sliders on the real /events, for the whole site: every page as under a dark glass
# (19 % darker, 5 px blur, cards at 5 %), and See all without its box, a little smaller. Done on the ground and the
# mosaic themselves (no layer over the page): ground #181b1f, cards at 0.04 and blurred 5 px.
class PageVeilTest < ApplicationSystemTestCase
  VEIL = <<~JS
    (() => {
      const b = getComputedStyle(document.body, "::before"), a = getComputedStyle(document.body, "::after");
      return [b.opacity, b.filter, getComputedStyle(document.body).backgroundColor, a.content];
    })()
  JS

  setup do
    organizer = event_organizers(:standard_organizer)
    @event = Tournament.create!(name: "Veil event", event_organizer: organizer, state: :registration_open,
                                start_time: 3.days.from_now, end_time: 3.days.from_now + 6.hours)
  end

  def assert_veil(where)
    opacity, filter, ground, over = page.evaluate_script(VEIL)
    assert_equal "0.04", opacity, "cards on #{where}"
    assert_equal "blur(5px)", filter, "blur on #{where}"
    assert_equal "rgb(24, 27, 31)", ground, "ground on #{where}"
    assert_equal "none", over, "nothing laid over the page on #{where}"
  end

  test "every page's mosaic sits under a dark glass, darker and out of focus" do
    { "events" => events_path, "rankings" => rankings_path, "organizers" => organizers_path,
      "an event page" => play_event_path(@event.slug) }.each do |where, path|
      visit path
      assert_selector "body.mosaic-bg"
      assert_veil(where)
    end
  end

  test "on a phone too" do
    use_phone_viewport
    visit events_path
    assert_veil("a phone")
  end

  test "the glass never covers the page: links and buttons still take the click" do
    visit events_path
    link = find("a[data-row-all]", match: :first)
    link.click
    assert_current_path(%r{/events/upcoming|/tournaments|/leagues})
  end

  test "computer: See all has no box and is a little smaller" do
    visit events_path
    link = find("a[data-row-all]", match: :first)

    look = "(function (e) { var s = getComputedStyle(e); return [s.backgroundColor, s.borderTopWidth, s.fontSize]; })"
    background, border, size = page.evaluate_script("#{look}(arguments[0])", link)
    assert_equal "rgba(0, 0, 0, 0)", background
    assert_equal "0px", border
    assert_equal "12px", size
  end
end
