# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-11: the points and win rate pushed further right so more of each name shows, in a
# tournament's standings and a league's. On a 390 px phone the Pts, Win % and "+" columns are as narrow as their
# contents need and the name takes the rest.
class StandingsNamesRoomTest < ApplicationSystemTestCase
  test "on a phone the name column has the room the number columns do not need" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)

    use_phone_viewport
    visit play_standings_path(tournament.slug)
    assert_selector "[data-standings-card] tbody tr"
    widths = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-standings-card] thead th")]
        .map((th) => ({ w: th.getBoundingClientRect().width, fits: th.scrollWidth <= th.clientWidth + 1 }))
    JS
    assert_operator widths[1]["w"], :>=, 200, "the name column is at least 200 px wide"
    assert(widths.all? { |th| th["fits"] }, "every header fits its column")
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth"), "nothing scrolls sideways"
  end
  test "on a phone the league standings give the name the room too" do
    league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)

    use_phone_viewport
    visit league_path(league, tab: "standings")
    assert_selector "[data-league-standings] tbody tr"
    name = page.evaluate_script(<<~JS)
      document.querySelectorAll("[data-league-standings] thead th")[1].getBoundingClientRect().width
    JS
    assert_operator name, :>=, 203, "the name column is at least 203 px wide"
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth"), "nothing scrolls sideways"
  end
  # Owner, 2026-12-11: the league standings in the tournament standings' letters (he prefers those).
  LETTERS = <<~JS
    ((rows) => { const tr = document.querySelector(rows);
      const cells = [...tr.cells].filter((c) => c.offsetWidth);
      return [cells[0].querySelector("span") || cells[0], cells[1].querySelector("a"), cells[2], cells[3]].map((el) => {
        const s = getComputedStyle(el); return [s.fontFamily.split(",")[0], s.fontSize, s.fontWeight].join(" "); }) })
  JS

  test "on a phone the league standings use the tournament standings' letters" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 10.minutes.ago)
    league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)

    use_phone_viewport
    visit play_standings_path(tournament.slug)
    assert_selector "[data-standings-card] tbody tr"
    want = page.evaluate_script("#{LETTERS}('[data-standings-card] tbody tr')")
    visit league_path(league, tab: "standings")
    assert_selector "[data-league-standings] tbody tr"
    assert_equal want, page.evaluate_script("#{LETTERS}('[data-league-standings] tbody tr')")
  end
end
