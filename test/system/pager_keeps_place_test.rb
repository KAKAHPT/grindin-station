# frozen_string_literal: true

require "application_system_test_case"

# Next / Previous under a long list opens the other page at the same place, not at the top.
class PagerKeepsPlaceTest < ApplicationSystemTestCase
  test "Next under the standings keeps the scroll" do
    tournament = TournamentBuilder.build(players: 60, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    visit play_standings_path(tournament.slug)
    following = find("a[rel=next]")
    page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", following)
    before = page.evaluate_script("window.scrollY")
    assert_operator before, :>, 200

    following.click

    assert_text "Page 2 of 3"
    assert_in_delta before, page.evaluate_script("window.scrollY"), 60
  end

  # Owner, 2026-12-06: « First and Last » beside Previous and Next; with "Page X of Y" they stay on one row of a
  # 375 px phone, in the three languages.
  test "on a phone the page count and the four pager buttons share one row" do
    tournament = TournamentBuilder.build(players: 60, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    use_phone_viewport(width: 375, height: 812)
    %w[en pt es].each do |locale|
      visit play_standings_path(tournament.slug, page: 2, locale: locale)
      assert_selector "nav.pagination a", count: 4
      row = page.evaluate_script(<<~JS)
        (() => {
          const box = document.querySelector("[data-standings-pages]");
          const parts = [box.querySelector("p"), ...box.querySelectorAll("nav.pagination a")].map((el) => el.getBoundingClientRect());
          const middles = parts.map((r) => Math.round(r.top + r.height / 2));
          return { rows: Math.max(...middles) - Math.min(...middles), inside: parts.every((r) => r.right <= box.getBoundingClientRect().right + 0.5),
                   apart: parts.every((r, i) => i === 0 || r.left >= parts[i - 1].right), small: Math.min(...parts.slice(1).map((r) => r.width)) };
        })()
      JS
      assert_operator row["rows"], :<=, 2, "#{locale}: one row"
      assert row["inside"], "#{locale}: nothing past the card's edge"
      assert row["apart"], "#{locale}: nothing overlaps"
      assert_operator row["small"], :>=, 30, "#{locale}: every button is big enough to tap"
    end
  end

  test "Last jumps to the last page and First back to the first" do
    tournament = TournamentBuilder.build(players: 60, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    visit play_standings_path(tournament.slug)

    find("a[data-pager-last]").click
    assert_text "Page 3 of 3"
    assert_no_selector "a[data-pager-last]"

    find("a[data-pager-first]").click
    assert_text "Page 1 of 3"
    assert_no_selector "a[data-pager-first]"
  end
end
