# frozen_string_literal: true

require "application_system_test_case"

# Changing page in the standings (owner, 2026-12-06). It was a plain visit, so the page jumped. On a phone the next
# page now opens at the start of the standings; on a computer the page stays where it was.
class StandingsPagesScrollTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 44, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
  end

  test "on a phone the next page opens at the start of the standings" do
    use_phone_viewport(width: 390, height: 600)
    visit play_standings_path(@tournament.slug)
    turn_page

    assert_operator page.evaluate_script("window.scrollY"), :>, 0
    top, bar = page.evaluate_script(<<~JS)
      [document.querySelector("[data-standings-search]").getBoundingClientRect().top,
       document.querySelector(".topbar").getBoundingClientRect().bottom]
    JS
    assert_in_delta bar + 10, top, 6, "the standings start right under the top bar"
  end

  test "on a computer the page stays where it was" do
    visit play_standings_path(@tournament.slug)
    before = turn_page

    assert_equal before, page.evaluate_script("window.scrollY")
  end

  private

  # Scrolls to the pager, goes to the next page in place and returns where the page was scrolled to.
  def turn_page
    page.execute_script("document.querySelector('[data-standings-pages]').scrollIntoView({ block: 'end' })")
    before = page.evaluate_script("window.scrollY")
    assert_operator before, :>, 40, "the page is scrolled down"
    page.execute_script("window.__body = document.body")
    find("[data-standings-pages] a[rel='next']").click
    assert_current_path(/page=2/)
    assert_selector "[data-standings-pages]", text: I18n.t("play.standings.page", page: 2, pages: 3)
    assert page.evaluate_script("window.__body === document.body"), "the page is refreshed in place"
    before
  end
end
