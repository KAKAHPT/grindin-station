# frozen_string_literal: true

require "application_system_test_case"

# Owner's pick A, 2026-12-15, computers only (1280 px and up): /events loses its banner, a quiet line invites people
# to organize, the filters become a bar held under the top bar (glass only while held), and each group is one
# sliding row of up to 12 tickets with round arrows and See all. Phones and tablets keep the page as it was.
class EventsComputerRowsTest < ApplicationSystemTestCase
  setup do
    @organizer = event_organizers(:standard_organizer)
    @upcoming = Array.new(14) { |i| upcoming_event(i) }
  end

  SHOWN = "(function (s) { return Array.prototype.filter.call(document.querySelectorAll(s), function (e) { " \
          "return e.getClientRects().length > 0; }).length; })(arguments[0])"

  def upcoming_event(index)
    Tournament.create!(name: "Row event #{format('%02d', index + 1)}", event_organizer: @organizer,
                       state: :registration_open, start_time: (index + 2).days.from_now,
                       end_time: (index + 2).days.from_now + 6.hours)
  end

  DESK_PIECES = %w[[data-organizer-invite] .desk-uppast .desk-arrow .desk-all .desk-extra].freeze

  def shown(selector) = page.evaluate_script(SHOWN, selector)

  def wait_until(seconds = 2)
    deadline = Time.current + seconds
    loop do
      return true if yield
      return false if Time.current > deadline

      sleep 0.05
    end
  end

  test "computer: the banner gives way, the invite and the Upcoming · Past switch sit above the rows" do
    visit events_path

    assert_selector "h1", text: "Events", visible: :all
    header = find("[data-list-header]", visible: :all)
    assert_equal 0, header.evaluate_script("this.getBoundingClientRect().height > 1 ? 1 : 0")
    assert_selector "[data-organizer-invite]", text: "Become an organizer"
    assert_selector "[data-desk-bar] .desk-uppast a", text: "Past"
    find("[data-desk-bar] .desk-uppast a", text: "Past").click
    assert_current_path(/filter=past/)
  end

  test "computer: an organizer is not invited to become one" do
    sign_in_as(users(:organizer_user))
    visit events_path

    assert_no_selector "[data-organizer-invite]"
  end

  test "computer: Upcoming events is one row of 12 with arrows, and See all opens every upcoming event by date" do
    visit events_path
    row = find("[data-next-up] [data-ticket-grid]")

    assert_equal 12, row.all(".lp-evr").size
    assert row.find(".desk-arrow-back", visible: :all).disabled?
    assert_not row.find(".desk-arrow-more").disabled?
    row.find(".desk-arrow-more").click
    assert_predicate row.find(".desk-arrow-back"), :visible?

    row.find("a[data-row-all]").click
    assert_current_path upcoming_events_path
    assert_selector "h1", text: "Upcoming events"
    names = all(".lp-evr h3").map(&:text)
    assert_equal @upcoming.map(&:name), names & @upcoming.map(&:name), "all of them, soonest first"
  end

  # Owner, 2026-12-21 (again, after 2026-12-16): a tournament in the Upcoming row is not shown again in Tournaments.
  test "computer: a tournament in the Upcoming row is not shown again in the Tournaments row" do
    visit events_path
    tournaments = all("[data-ticket-grid]").find { |grid| grid.has_css?("a[data-row-all][href='#{tournaments_path}']") }

    assert tournaments
    assert_no_selector "[data-ticket-grid] .desk-dup", visible: :visible
    names = tournaments.all(".lp-evr h3").map(&:text)
    assert_not_includes names, @upcoming[0].name
    assert_not_includes names, @upcoming[4].name
  end

  test "computer: the bar is held under the top bar with glass only once the page moves" do
    visit events_path
    bar = find("[data-desk-bar]")

    assert_not bar[:"data-stuck"]
    page.execute_script("window.scrollTo(0, 900)")
    assert_selector "[data-desk-bar][data-stuck]"
    assert_in_delta 56, bar.evaluate_script("this.getBoundingClientRect().top"), 1
    assert(wait_until { bar.evaluate_script("getComputedStyle(this, '::before').opacity") == "1" }, "the glass shows")

    find("[data-filter-fold-toggle]").click
    panel_height = find(".filter-fold-panel").evaluate_script("this.getBoundingClientRect().height")
    assert_in_delta page.evaluate_script("window.innerHeight"), panel_height, 2
  end

  # The phone's own bar, held on the way down since 2026-12-22, is in events_phone_bar_test.
  test "phone: the page keeps its title, four upcoming events and none of the computer's pieces" do
    use_phone_viewport
    visit events_path

    assert_selector "[data-list-header] h1", text: "Events", visible: :all
    assert_equal 4, find("[data-next-up] [data-ticket-grid]").all(".lp-evr").size
    DESK_PIECES.each { |selector| assert_equal 0, shown(selector), selector }
    assert_selector "[data-slide-toggle]"
  end

  test "tablet: no computer piece shows" do
    page.current_window.resize_to(1024, 900)
    visit events_path

    assert_selector "[data-list-header] h1", text: "Events"
    DESK_PIECES.each { |selector| assert_equal 0, shown(selector), selector }
  ensure
    page.current_window.resize_to(1280, 960)
  end
end
