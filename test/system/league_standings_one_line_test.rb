# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-06: in the league standings a long name went onto a second line. Every name stays on one line (cut
# with an ellipsis), the table never scrolls sideways, and the rank column is just wide enough for three digits.
# Later the same day: on an iPhone "Win %" broke onto two lines; every header is one line, and a three-digit place
# (100 and up) keeps its row one line high and the table inside the screen.
class LeagueStandingsOneLineTest < ApplicationSystemTestCase
  LONG = "Bartholomew Alexander Montgomery-Whitfield of the Northern Isles"
  FACTS = <<~JS
    (() => {
      const table = document.querySelector("[data-league-standings] table");
      const link = [...table.querySelectorAll("tbody td a")].find((a) => a.textContent.includes("Bartholomew"));
      const rows = [...table.querySelectorAll("tbody tr[data-league-row]")].map((tr) => Math.round(tr.getBoundingClientRect().height));
      const rank = table.querySelector("thead th").getBoundingClientRect().width;
      const scroller = table.parentElement;
      const lines = (el) => { const range = document.createRange(); range.selectNodeContents(el);
                              return new Set([...range.getClientRects()].map((r) => Math.round(r.top))).size; };
      const headers = [...table.querySelectorAll("thead th")].filter((th) => th.offsetParent).map((th) => [th.textContent.trim(), lines(th)]);
      const facts = { lines: link.getClientRects().length, linkHeight: link.getBoundingClientRect().height, rows: rows,
                      rank: rank, overflow: scroller.scrollWidth - scroller.clientWidth, headers: headers };
      // A place of three digits, as in a league of a hundred players or more.
      table.querySelectorAll("tbody tr[data-league-row] td:first-child").forEach((td) => { td.textContent = "100"; });
      facts.bigRows = [...table.querySelectorAll("tbody tr[data-league-row]")].map((tr) => Math.round(tr.getBoundingClientRect().height));
      facts.bigRankLines = lines(table.querySelector("tbody td:first-child"));
      facts.bigOverflow = scroller.scrollWidth - scroller.clientWidth;
      facts.widths = [...table.querySelectorAll("thead th")].filter((th) => th.offsetParent).map((th) => Math.round(th.getBoundingClientRect().width)).join(",") + " of " + scroller.clientWidth;
      return facts;
    })()
  JS

  setup do
    @league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    @league.event_participants.order(:created_at).first.player.user.update!(name: LONG)
  end

  test "on a phone a long name stays on one line and nothing scrolls sideways" do
    use_phone_viewport(width: 390, height: 844)
    visit league_path(@league, tab: "standings")
    assert_one_line_and_fits
  end

  test "on a small phone in Spanish (the longest headers) nothing scrolls sideways either" do
    use_phone_viewport(width: 360, height: 780)
    visit league_path(@league, tab: "standings", locale: "es")
    assert_one_line_and_fits
  end

  test "on a small phone in Portuguese (longer headers) nothing scrolls sideways either" do
    use_phone_viewport(width: 360, height: 780)
    visit league_path(@league, tab: "standings", locale: "pt")
    assert_one_line_and_fits
  end

  test "on a computer a long name stays on one line and the rank column is narrow" do
    visit league_path(@league, tab: "standings")
    assert_one_line_and_fits
  end

  private

  def assert_one_line_and_fits
    assert_selector "[data-league-standings] tbody tr[data-league-row]", count: 5
    facts = page.evaluate_script(FACTS)
    assert_equal 1, facts["lines"], "the long name is one line"
    assert_operator facts["linkHeight"], :<, 24, "the long name is one line high"
    assert_equal 1, facts["rows"].uniq.size, "every row has the same height: #{facts['rows']}"
    assert_operator facts["overflow"], :<=, 0, "the standings do not scroll sideways"
    assert_headers_and_big_places(facts)
  end

  def assert_headers_and_big_places(facts)
    assert_operator facts["rank"], :<=, 56, "the rank column fits three digits and no more"
    facts["headers"].each { |text, lines| assert_equal 1, lines, "the #{text} header is one line" }
    assert_equal 1, facts["bigRankLines"], "a three-digit place is one line"
    assert_equal facts["rows"], facts["bigRows"], "a three-digit place keeps the rows one line high"
    assert_operator facts["bigOverflow"], :<=, 0, "a three-digit place does not scroll sideways (#{facts['widths']})"
  end
end
