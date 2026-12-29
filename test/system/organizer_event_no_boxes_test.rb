# frozen_string_literal: true

require "application_system_test_case"

# Inside an event, in Organizer mode (2026-12-23): the Overview has no boxes at all, and the roster's figures,
# search and buttons stand on the page, over the only box left, the table's. On a phone nothing passes the edge.
class OrganizerEventNoBoxesTest < ApplicationSystemTestCase
  SCREENS = [[390, 844], [360, 740], [768, 1024], [1280, 900]].freeze

  setup do
    organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 6, organizer: organizer, state: :registration_open)
    @event.update!(price: 10, currency: "euro", name: "Torneio de Inverno de Commander Competitivo de Lisboa")
    waiting = @event.event_participants.last
    waiting.assign_attributes(waitlisted: true, waitlist_position: 1)
    waiting.save!(validate: false)
    sign_in_as users(:organizer_user)
  end

  def fits(where)
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth"), "the page scrolls sideways at #{where}"
  end

  # The top and the bottom of a part of the page.
  def edges(part)
    find(part).evaluate_script("(({ top, bottom }) => [top, bottom])(this.getBoundingClientRect())")
  end

  # Where the words of the first such part start.
  def text_left(part)
    find(part, match: :first).evaluate_script(<<~JS)
      ((el) => { const range = document.createRange(); range.selectNodeContents(el); return range.getBoundingClientRect().left; })(this)
    JS
  end

  test "the Overview has no boxes and its next step is the first thing on it" do
    SCREENS.each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_tournament_path(@event)

      boxes = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-overview] :is(section, div, dl, ul, li)")].filter((part) => {
          const s = getComputedStyle(part);
          return s.backgroundColor !== "rgba(0, 0, 0, 0)" || s.boxShadow !== "none" || s.borderTopWidth !== "0px";
        }).length
      JS
      assert_equal 0, boxes, "a box on the Overview at #{width} px"
      assert_operator edges("[data-overview-next]").first, :<, edges("[data-overview-counters]").first
      fits "#{width} px"
    end
  end

  # The banner's text stood 16 px to the right of the page's.
  test "on a computer the banner's text and the page under it start on one line" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit organizer_tournament_path(@event)
    title = text_left("[data-tournament-hero] .co-title")
    ["[data-overview-next] h2", "[data-overview-counters] b", "[data-overview-lately] h3"].each do |part|
      assert_in_delta title, text_left(part), 0.5, part
    end
  end

  # The figures and what happened at the left, the format and the files at the right; under 900 px one after the other.
  test "the Overview is two columns on a computer and one on a phone" do
    parts = %w[counters lately format export].map { |part| "[data-overview-#{part}]" }
    { 1440 => 2, 1024 => 2, 768 => 1, 390 => 1 }.each do |width, columns|
      use_phone_viewport(width: width, height: 900)
      visit organizer_tournament_path(@event)

      lefts = parts.map { |part| find(part).evaluate_script("Math.round(this.getBoundingClientRect().left)") }
      assert_equal columns, lefts.uniq.size, "#{width} px"
      assert_equal lefts[0], lefts[1], "#{width} px"
      assert_equal lefts[2], lefts[3], "#{width} px"
    end
  end

  test "the Overview reads well: 16 px letters, 14 px for what is secondary, each value on its label's line" do
    use_phone_viewport(width: 1440, height: 900)
    visit organizer_tournament_path(@event)

    sizes = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-overview] :is(h3, dt, dd, li b, li a > span:first-child, small, i, p)")]
        .map((part) => [part.tagName, parseFloat(getComputedStyle(part).fontSize)])
    JS
    by_tag = sizes.group_by(&:first).transform_values { |parts| parts.map(&:last).uniq }
    assert_operator by_tag.values.flatten.min, :>=, 14
    assert_equal [[16.0]], by_tag.values_at("DT", "DD", "B").uniq
    assert_equal [20.0], by_tag["H3"]
    tops = %w[dt dd].map { |tag| edges("[data-overview-format] dl > div:first-child #{tag}").first }
    assert_in_delta tops[0], tops[1], 1
  end

  test "the roster's figures are bare words over the table's box, and the picked one is gold" do
    SCREENS.each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit polymorphic_path([:organizer, @event, :event_participants], layout: "application", status: "enrolled")

      picked = find("[data-roster-tools] [data-roster-filter=enrolled][aria-current]")
      assert_equal ["rgb(243, 227, 166)", "rgb(233, 213, 140)"], picked.evaluate_script(<<~JS)
        (({ color, borderBottomColor }) => [color, borderBottomColor])(getComputedStyle(this))
      JS
      grounds = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-roster-filter]")].map((part) => getComputedStyle(part).backgroundColor)
      JS
      assert_equal ["rgba(0, 0, 0, 0)"], grounds.uniq, "a patch behind a figure at #{width} px"
      assert_operator edges("[data-roster-tools]").last, :<=, edges("[data-roster-box]").first,
                      "the figures touch the table's box at #{width} px"
      fits "#{width} px"
    end
  end
end
