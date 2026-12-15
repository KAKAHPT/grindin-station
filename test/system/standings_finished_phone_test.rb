# frozen_string_literal: true

require "application_system_test_case"

# Public standings on a phone (owner, 2026-12-14): no "You" chip (it only took the name's room; the row's own light
# still marks the viewer), the decklist in its own column beside the "+", and once the tournament has finished the
# row is the place, the player, Pts, the decklist and the "+", with Win % inside the "+".
class StandingsFinishedPhoneTest < ApplicationSystemTestCase
  # The column titles a reader sees (the "+" and decklist columns are named only for screen readers).
  HEADS = <<~JS
    [...document.querySelectorAll("[data-standings-card] thead th")]
      .filter((th) => th.getBoundingClientRect().width > 0)
      .map((th) => {
        const walker = document.createTreeWalker(th, NodeFilter.SHOW_TEXT);
        let text = "", node;
        while ((node = walker.nextNode())) {
          const box = node.parentElement;
          if (!box.closest(".sr-only") && box.getBoundingClientRect().width > 0) text += node.textContent;
        }
        return text.replace(/\s+/g, " ").trim().toUpperCase();
      })
      .filter(Boolean)
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 0, show_decklists: true, # rubocop:disable Rails/SkipsModelValidations
                               decklist_rule: "organizer")
    @tournament.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => :draw })
    @me = @tournament.event_participants.order(:created_at).first
    @me.update_columns(decklist: "https://moxfield.com/decks/abc123") # rubocop:disable Rails/SkipsModelValidations
    @me.player.user.update!(password: "password123", name: "Maximiliano Bartolomeu Vasconcelos")
    use_phone_viewport(width: 375, height: 812)
    sign_in_as(@me.player.user)
  end

  test "while it runs: no You chip, Win % stays a column" do
    visit play_standings_path(@tournament.slug)
    assert_selector "tr[data-me]"
    assert_no_selector "[data-standings-card] [data-you]"
    assert_equal ["#", "PLAYER", "PTS", "WIN %"], visible_heads
  end

  test "finished: Pts, then the decklist beside the +, no Win % column" do
    @tournament.update!(state: :finished)
    visit play_standings_path(@tournament.slug)

    assert_no_selector "[data-standings-card] [data-you]"
    assert_equal ["#", "PLAYER", "PTS"], visible_heads
    cells = page.evaluate_script(<<~JS)
      (() => {
        const row = document.querySelector("tr[data-me]");
        const visible = [...row.children].filter((cell) => cell.getBoundingClientRect().width > 0);
        const deck = row.querySelector("a[data-decklist-link]"), more = row.querySelector("[data-standing-more]");
        const scroller = document.querySelector("[data-standings-card] .overflow-x-auto");
        return { count: visible.length, deckCell: visible.indexOf(deck.closest("td")), moreCell: visible.indexOf(more.closest("td")),
                 gap: more.getBoundingClientRect().left - deck.getBoundingClientRect().right,
                 nameCellHasDeck: !!row.querySelector("th a[data-decklist-link]"),
                 fits: scroller.scrollWidth <= scroller.clientWidth };
      })()
    JS
    assert_equal 5, cells["count"], cells.inspect
    assert_equal [3, 4], [cells["deckCell"], cells["moreCell"]], cells.inspect
    assert_not cells["nameCellHasDeck"], cells.inspect
    assert_operator cells["gap"], :<=, 16, cells.inspect
    assert cells["fits"], "nothing scrolls sideways: #{cells.inspect}"
  end

  test "finished: the + opens Win % with OWP, adding no column" do
    @tournament.update!(state: :finished)
    visit play_standings_path(@tournament.slug)

    find("tr[data-me] [data-standing-more]").click
    opened = find("tr[data-standing-detail]", visible: :visible)
    assert_includes opened.text.upcase, I18n.t("standings.columns.win_rate").upcase
    assert_includes opened.text, "OWP"
    edge = page.evaluate_script(<<~JS)
      document.querySelector("[data-standings-card]").getBoundingClientRect().right -
        document.querySelector("tr[data-me] [data-standing-more]").getBoundingClientRect().right
    JS
    assert_operator edge, :<=, 20, "the open detail row adds no empty columns"
  end

  private

  def visible_heads = page.evaluate_script(HEADS)

  # Owner on a phone, 2026-12-15: with no round clock beside it (the tournament over), the search stopped short of the
  # standings card's right edge; it takes the whole width.
  test "finished: the search runs the whole width of the standings" do
    @tournament.update!(state: :finished)
    visit play_standings_path(@tournament.slug)

    edges = page.evaluate_script(<<~JS)
      [document.querySelector("[data-standings-search] label").getBoundingClientRect().right,
       document.querySelector("[data-standings-card]").getBoundingClientRect().right]
    JS
    assert_in_delta edges.last, edges.first, 1.5, edges.inspect
  end
end
