# frozen_string_literal: true

require "application_system_test_case"

# Changing round on the pairings (owner on a phone, 2026-12-13): Round 4, Round 5, the Top 10… sent the page back to
# its top. The page is refreshed in place now and the round buttons stay where they were on the screen, as the
# standings pager does. On a phone the stages are picked from the round button (owner, 2026-12-13); the button
# stays where it was.
class PairingsRoundsInPlaceTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 32, organizer: event_organizers(:standard_organizer))
    @tournament.update_columns(swiss_rounds_count: 2, top_cut_size: 13) # rubocop:disable Rails/SkipsModelValidations
    [1, 2].each do |number|
      @tournament.rounds.create!(type: SwissRound, number: number)
      TournamentBuilder.play_round!(@tournament, winners: (1..8).index_with(0))
    end
    @tournament.rounds.create!(type: SingleEliminationRound, number: 3).update!(published: true)
  end

  test "on a phone the round buttons stay where they were, from round to round and to the cut" do
    use_phone_viewport(width: 390, height: 700)
    visit play_pairings_path(@tournament.slug, round: 2)

    at = menu_top_before_pick("Round 1")
    assert_selector "[data-round-menu] summary", text: "Round 1"
    sleep 0.5
    assert_in_delta at, menu_top, 3, "Round 2 → Round 1"
    assert page.evaluate_script("window.__body === document.body"), "the page is refreshed in place"

    at = menu_top_before_pick("Top 13")
    assert_selector "[data-round-menu] summary", text: "Top 13"
    sleep 0.5
    assert_in_delta at, menu_top, 3, "Round 1 → Top 13"
    assert_current_path(/round=3/)
    assert page.evaluate_script("window.__body === document.body"), "the cut is refreshed in place too"
  end

  # Safari on an iPhone moves the page while the morph swaps the tables (see standings_pages_scroll_test); the round
  # buttons must still end where they were.
  test "on a phone the round buttons come back even if the browser moves the page during the swap" do
    use_phone_viewport(width: 390, height: 700)
    visit play_pairings_path(@tournament.slug, round: 2)
    page.execute_script(<<~JS)
      document.addEventListener("turbo:before-morph-element", () => {
        if (window.__moved) return;
        window.__moved = true;
        window.scrollTo(0, document.documentElement.scrollHeight);
      });
    JS

    at = menu_top_before_pick("Round 1")
    assert_selector "[data-round-menu] summary", text: "Round 1"
    sleep 0.5
    assert page.evaluate_script("window.__moved"), "the page was moved during the swap"
    assert_in_delta at, menu_top, 3
  end

  test "on a computer the round buttons stay where they were" do
    visit play_pairings_path(@tournament.slug, round: 2)

    at = selector_top_before_click("1")
    assert_selector "[data-round-selector] a[aria-current=page]", text: "1"
    sleep 0.5
    assert_in_delta at, selector_top, 3
  end

  private

  def menu_top = page.evaluate_script("document.querySelector('[data-round-menu]').getBoundingClientRect().top")

  # Phones: scrolls the page so the round button sits a little under the top of the screen, opens it, picks a stage
  # and returns where the button was on the screen.
  def menu_top_before_pick(label)
    page.execute_script(<<~JS)
      const menu = document.querySelector('[data-round-menu]');
      window.scrollTo(0, window.scrollY + menu.getBoundingClientRect().top - 160);
      window.__body = document.body;
    JS
    assert_operator page.evaluate_script("window.scrollY"), :>, 40, "the page is scrolled down"
    at = menu_top
    find("[data-round-menu] summary").click
    find("[data-round-menu] a", text: label, exact_text: true).click
    at
  end

  def selector_top = page.evaluate_script("document.querySelector('[data-round-selector]').getBoundingClientRect().top")

  # Scrolls the page so the round buttons sit a little under the top of the screen, clicks one and returns where the
  # buttons were on the screen.
  def selector_top_before_click(label)
    page.execute_script(<<~JS)
      const nav = document.querySelector('[data-round-selector]');
      window.scrollTo(0, window.scrollY + nav.getBoundingClientRect().top - 160);
      window.__body = document.body;
    JS
    assert_operator page.evaluate_script("window.scrollY"), :>, 40, "the page is scrolled down"
    at = selector_top
    find("[data-round-selector] a", text: label, exact_text: true).click
    at
  end
end
