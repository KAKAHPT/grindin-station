# frozen_string_literal: true

require "application_system_test_case"

# Changing page in the standings (owner, 2026-12-06). It was a plain visit, so the page jumped. The page now stays
# where it was, on a phone too (owner on a phone, 2026-12-12: going page by page, he had to scroll back down to the
# pager every time; it used to move to the start of the standings).
class StandingsPagesScrollTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 44, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
  end

  test "on a phone the page stays where it was, by the pager" do
    use_phone_viewport(width: 390, height: 600)
    visit play_standings_path(@tournament.slug)
    before = turn_page
    sleep 0.5 # what used to move the page ran just after the new page was drawn

    assert_in_delta before, page.evaluate_script("window.scrollY"), 10
  end

  # Safari on an iPhone (owner, 2026-12-13, it came back): while the rows are swapped the page is short for a moment
  # and Safari moves it, so it ended at the bottom of the page. Chrome does not, so the test moves the page to the end
  # in the middle of the swap, as Safari does, and the page must still end where it was.
  test "on a phone the page comes back where it was even if the browser moves it during the swap" do
    use_phone_viewport(width: 390, height: 600)
    visit play_standings_path(@tournament.slug)
    page.execute_script(<<~JS)
      document.addEventListener("turbo:before-morph-element", () => {
        if (window.__moved) return;
        window.__moved = true;
        window.scrollTo(0, document.documentElement.scrollHeight);
      });
    JS
    before = turn_page
    sleep 0.5

    assert page.evaluate_script("window.__moved"), "the page was moved during the swap"
    assert_in_delta before, page.evaluate_script("window.scrollY"), 10
  end

  # The last page has fewer rows (owner on an iPhone, 2026-12-13: Next to the last page of a large event still went to
  # the bottom). Keeping the scroll there left the page at its end with the pager above the screen, and Previous from
  # the last page put it below the screen. The pager now stays where it was on the screen, under the finger.
  test "on a phone the pager stays in place going to the shorter last page and back" do
    use_phone_viewport(width: 390, height: 600)
    visit play_standings_path(@tournament.slug, page: 2)
    at = pager_top_before_click("next")
    assert_selector "[data-standings-pages]", text: I18n.t("play.standings.page", page: 3, pages: 3)
    sleep 0.5
    assert_in_delta at, pager_top, 3, "Next to the last page"

    at = pager_top_before_click("prev")
    assert_selector "[data-standings-pages]", text: I18n.t("play.standings.page", page: 2, pages: 3)
    sleep 0.5
    assert_in_delta at, pager_top, 3, "Previous from the last page"
  end

  test "on a phone the pager stays in place on the last page even if the browser moves it during the swap" do
    use_phone_viewport(width: 390, height: 600)
    visit play_standings_path(@tournament.slug, page: 2)
    page.execute_script(<<~JS)
      document.addEventListener("turbo:before-morph-element", () => {
        if (window.__moved) return;
        window.__moved = true;
        window.scrollTo(0, document.documentElement.scrollHeight);
      });
    JS
    at = pager_top_before_click("next")
    assert_selector "[data-standings-pages]", text: I18n.t("play.standings.page", page: 3, pages: 3)
    sleep 0.5
    assert page.evaluate_script("window.__moved"), "the page was moved during the swap"
    assert_in_delta at, pager_top, 3
  end

  test "on a computer the page stays where it was" do
    visit play_standings_path(@tournament.slug)
    before = turn_page

    # A few pixels either way: the next page's names are not the same lengths.
    assert_in_delta before, page.evaluate_script("window.scrollY"), 10
  end

  private

  def pager_top = page.evaluate_script("document.querySelector('[data-standings-pages]').getBoundingClientRect().top")

  # Puts the pager in the middle of the screen, clicks Previous or Next and returns where the pager was on the screen.
  def pager_top_before_click(rel)
    page.execute_script("document.querySelector('[data-standings-pages]').scrollIntoView({ block: 'center' })")
    at = pager_top
    find("[data-standings-pages] a[rel='#{rel}']").click
    at
  end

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
