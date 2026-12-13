# frozen_string_literal: true

require "application_system_test_case"

# Back to the top on the pairings and the standings (owner, 2026-12-13): hidden at the top of the page, shown once the
# page is scrolled down more than a screen, a tap takes the page back to the top of the list being read (owner, later
# that day: not the page's top): the pairings' round and search line, the standings' search, just under the bars that
# stay on screen. Other event pages have none.
class ToTopTest < ApplicationSystemTestCase
  SPOT = <<~JS
    (() => {
      const bars = [...document.querySelectorAll(".topbar, .event-bar")].filter((bar) => bar.offsetParent)
        .map((bar) => bar.getBoundingClientRect().bottom);
      return { top: document.querySelector(arguments[0]).getBoundingClientRect().top,
               bars: Math.max(0, ...bars), y: window.scrollY };
    })()
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 40, organizer: event_organizers(:standard_organizer))
    @tournament.update_columns(swiss_rounds_count: 3) # rubocop:disable Rails/SkipsModelValidations
    @tournament.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(@tournament, winners: (1..10).index_with(0))
  end

  test "on a phone the pairings show it once scrolled down and it goes back to the top of the pairings" do
    use_phone_viewport(width: 390, height: 700)
    visit play_pairings_path(@tournament.slug)

    assert_hidden_button
    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")
    assert_selector "button[data-to-top][data-shown]"
    sleep 0.3 # the fade in ends
    assert_equal "1", style("opacity")
    # Owner's option A (2026-12-13): dark see-through glass, a fine light edge, rounded corners.
    assert_equal "rgba(18, 21, 25, 0.55)", style("backgroundColor")
    assert_equal "rgba(255, 255, 255, 0.14)", style("borderTopColor")
    assert_equal "14px", style("borderTopLeftRadius")
    assert_equal "50px", style("width")

    find("button[data-to-top]").click
    assert_list_top("#pairings-search")
    assert_hidden_button
  end

  test "on a computer the standings' button goes back to the standings' search" do
    page.driver.browser.manage.window.resize_to(1280, 700)
    visit play_standings_path(@tournament.slug)

    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")
    assert_selector "button[data-to-top][data-shown]"
    find("button[data-to-top]").click
    assert_list_top("[data-standings-search] input[type=search]")
  end

  test "the standings have it too, and a live refresh keeps it shown" do
    use_phone_viewport(width: 390, height: 700)
    visit play_standings_path(@tournament.slug)

    assert_hidden_button
    page.execute_script("window.scrollTo(0, window.innerHeight * 2)")
    assert_selector "button[data-to-top][data-shown]"

    page.execute_script("Turbo.session.refresh(location.href)")
    sleep 0.6
    assert_selector "button[data-to-top][data-shown]"
  end

  test "the event page has none" do
    visit play_event_path(@tournament.slug)

    assert_selector "h1"
    assert_no_selector "button[data-to-top]", visible: :all
  end

  private

  def assert_hidden_button
    assert_selector "button[data-to-top]:not([data-shown])", visible: :all
    sleep 0.3
    assert_equal "0", style("opacity")
  end

  # The list's first line (the search box) sits just under whatever stays on top of the screen (the top bar, and on a
  # phone the event's Menu bar), and the page is not back at its very top.
  def assert_list_top(selector)
    sleep 1 # the smooth scroll ends
    spot = page.evaluate_script(SPOT.sub("arguments[0]", selector.to_json))
    assert_operator spot["y"], :>, 0, "the page did not go back to its very top"
    assert_operator spot["top"], :>=, spot["bars"] - 1, "the list's first line is under the bars"
    assert_operator spot["top"], :<=, spot["bars"] + 24, "the list's first line is at the top of the screen"
  end

  def style(property)
    page.evaluate_script("getComputedStyle(document.querySelector('button[data-to-top]')).#{property}")
  end
end
