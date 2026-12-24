# frozen_string_literal: true

require "application_system_test_case"

# The pairings' round button on a phone (owner, 2026-12-13): instead of the row of round buttons, one button that
# names the round on show ("Round 2 ⌄") and opens every stage under it in the deck picker's dark list. It shares one
# line with the search, and nothing scrolls sideways. Computers keep the row.
class PairingsRoundMenuTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 32, organizer: event_organizers(:standard_organizer))
    @tournament.update_columns(swiss_rounds_count: 2, top_cut_size: 13) # rubocop:disable Rails/SkipsModelValidations
    [1, 2].each do |number|
      @tournament.rounds.create!(type: SwissRound, number: number)
      TournamentBuilder.play_round!(@tournament, winners: (1..8).index_with(0))
    end
    @tournament.rounds.create!(type: SingleEliminationRound, number: 3).update!(published: true)
  end

  test "on a phone the button and the search share one line and the list opens under the button" do
    use_phone_viewport(width: 390, height: 844)
    visit play_pairings_path(@tournament.slug, round: 2)

    assert_selector "[data-round-menu] summary", text: "Round 2"
    button = rect("[data-round-menu] summary")
    search = rect("#pairings-search")
    assert_in_delta button["mid"], search["mid"], 3, "the button and the search are on one line"
    assert_operator button["right"], :<=, search["left"]
    assert_equal 390, page.evaluate_script("document.documentElement.scrollWidth"), "nothing scrolls sideways"
    assert_no_selector "[data-round-menu] a", visible: :visible

    find("[data-round-menu] summary").click
    within("[data-round-menu] nav") do
      assert_equal ["Round 1", "Round 2", "Top 13"], all("a", visible: :visible).map(&:text)
      assert_selector "a[aria-current=page]", text: "Round 2"
    end
    panel = rect("[data-round-menu] nav")
    assert_operator panel["top"], :>=, button["bottom"], "the list opens under the button"
    assert_equal "rgba(30, 34, 39, 0.97)", style("[data-round-menu] nav", "backgroundColor")
    assert_equal "rgba(255, 255, 255, 0.08)", style("[data-round-menu] a[aria-current=page]", "backgroundColor")
  end

  # Owner on an iPhone, 2026-12-13: with the list open the top bar went away and the page would not scroll. The list
  # is not the Judge Center's sheet: the page behind it scrolls and the top bar stays.
  test "with the list open the page still scrolls and the top bar stays" do
    use_phone_viewport(width: 390, height: 844)
    visit play_pairings_path(@tournament.slug, round: 2)

    find("[data-round-menu] summary").click
    assert_selector "[data-round-menu] nav a", count: 3, visible: :visible
    assert_equal "visible", page.evaluate_script("getComputedStyle(document.documentElement).overflowY")
    assert_equal "visible", page.evaluate_script("getComputedStyle(document.body).overflowY")
    page.execute_script("window.scrollTo(0, 400)")
    assert_operator page.evaluate_script("window.scrollY"), :>, 0, "the page scrolls with the list open"
    top = page.evaluate_script("document.querySelector('.topbar').getBoundingClientRect().top")
    assert_in_delta 0, top, 1, "the top bar stays at the top of the screen"
    assert_selector "[data-round-menu] nav a", count: 3, visible: :visible
  end

  test "a tap outside or Escape closes the list; a pick closes it and shows that round" do
    use_phone_viewport(width: 390, height: 844)
    visit play_pairings_path(@tournament.slug, round: 2)

    find("[data-round-menu] summary").click
    assert_selector "[data-round-menu] nav a", count: 3, visible: :visible
    find_by_id("pairings-search").click
    assert_no_selector "[data-round-menu] nav a", visible: :visible

    find("[data-round-menu] summary").click
    find("[data-round-menu] summary").send_keys(:escape)
    assert_no_selector "[data-round-menu] nav a", visible: :visible

    find("[data-round-menu] summary").click
    find("[data-round-menu] a", text: "Round 1", exact_text: true).click
    assert_selector "[data-round-menu] summary", text: "Round 1"
    assert_no_selector "[data-round-menu] nav a", visible: :visible
    assert_current_path(/round=1/)
  end

  # Someone else's change refreshes the pairings by morph; an open list stays open (owner: nobody loses what they do).
  test "a live refresh leaves an open list open" do
    use_phone_viewport(width: 390, height: 844)
    visit play_pairings_path(@tournament.slug, round: 2)

    find("[data-round-menu] summary").click
    page.execute_script("Turbo.session.refresh(location.href)")
    sleep 0.6
    assert_selector "[data-round-menu] nav a", count: 3, visible: :visible
  end

  test "on a computer the row of round buttons stays and the button is not shown" do
    visit play_pairings_path(@tournament.slug, round: 2)

    assert_selector "[data-round-selector] a", text: "Top 13", visible: :visible
    assert_no_selector "[data-round-menu]", visible: :visible
  end

  private

  def rect(selector)
    page.evaluate_script(<<~JS)
      (() => { const r = document.querySelector(#{selector.to_json}).getBoundingClientRect();
               return { top: r.top, bottom: r.bottom, left: r.left, right: r.right, mid: (r.top + r.bottom) / 2 }; })()
    JS
  end

  def style(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
