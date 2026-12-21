# frozen_string_literal: true

require "application_system_test_case"

# Public event page (owner, 2026-12-05): the About box and its text a step lighter, like the league page's boxes, under
# a dark title band; "Waiting for pairings", the standings' rows and the pairings' pods lighter too (the pods with a
# thin light edge); on a short page the footer sits at the bottom of the screen.
# New look (owner's pick B, 2026-12-12): the About and waiting boxes are lined glass boxes (rgb(28 32 37 / 0.8), a 1 px
# white 0.10 edge) and the About's text is white.
class EventPageBoxesTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include SeenColour

  test "the About box is a lined glass box and the text in it is white" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    tournament.update!(description: "A stop of the European cEDH League.")
    visit play_event_path(tournament.slug)
    assert_selector "[data-about] .markdown", text: "European cEDH League"

    box, text = page.evaluate_script(<<~JS)
      (() => {
        const sum = (c) => c.match(/\\d+/g).slice(0, 3).map(Number).reduce((a, b) => a + b);
        const about = getComputedStyle(document.querySelector("[data-about]"));
        return [about.backgroundColor + " " + about.borderTopWidth + " " + about.borderTopColor,
                sum(getComputedStyle(document.querySelector("[data-about] .markdown")).color)];
      })()
    JS
    assert_equal "rgba(28, 32, 37, 0.8) 1px rgba(255, 255, 255, 0.1)", box, "the About box is a lined glass box"
    assert_operator seen("[data-about] > .card-title"), :<=, 150, "its title band stays dark"
    assert_equal 765, text, "the text below is white"
  end

  # Owner on a phone, 2026-12-21: "Waiting for pairings" floats on the background, no box (data-empty-note).
  test "waiting for pairings has no box and the footer sits at the bottom of a short page" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    visit play_pairings_path(tournament.slug)
    assert_text I18n.t("play.tables.waiting")
    box = page.evaluate_script(<<~JS)
      (() => { const s = getComputedStyle(document.querySelector("[data-waiting-pairings]"));
               return [s.backgroundColor, s.borderTopWidth, s.boxShadow]; })()
    JS
    assert_equal ["rgba(0, 0, 0, 0)", "0px", "none"], box, "no box around the note"
    assert_footer_at_the_bottom

    visit play_standings_path(tournament.slug)
    assert_footer_at_the_bottom
  end

  # Owner, 2026-12-08: on a computer Pairings showed "Waiting for pairings" across the whole page, My table in a narrow
  # column in the middle; Pairings now has the same column.
  test "on a computer waiting for pairings sits in a narrow centred column, as on My table" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    visit play_pairings_path(tournament.slug)
    assert_selector "[data-waiting-pairings]"
    width, left, right = page.evaluate_script(<<~JS)
      (() => {
        const box = document.querySelector("[data-waiting-pairings]").getBoundingClientRect();
        return [box.width, box.left, document.documentElement.clientWidth - box.right];
      })()
    JS
    assert_operator width, :<=, 448, "the box is as narrow as My table's column (#{width}px)"
    assert_in_delta left, right, 2, "the box is centred"
  end

  # New look, option 3 "thin lines" (owner, 2026-12-12): no stripes, a thin light line between the rows.
  test "the standings rows are thin lines, as the league standings" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
    TournamentBuilder.play_round!(tournament, winners: { 1 => 0, 2 => 1 })
    visit play_standings_path(tournament.slug)
    assert_selector "[data-standings-card] tbody tr", minimum: 2
    first = "[data-standings-card] tbody tr:nth-child(1 of :not([data-standing-detail]))"
    second = "[data-standings-card] tbody tr:nth-child(2 of :not([data-standing-detail]))"
    assert_equal seen(first), seen(second), "no stripes"
    line = page.evaluate_script("getComputedStyle(document.querySelector(#{second.to_json})).borderTopColor")
    assert_equal "rgba(255, 255, 255, 0.08)", line
  end

  # Owner, 2026-12-09: the rows keep their colour under the pointer.
  test "the standings rows do not change colour under the pointer" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
    TournamentBuilder.play_round!(tournament, winners: { 1 => 0, 2 => 1 })
    visit play_standings_path(tournament.slug)
    %w[1 2].each do |n|
      row = "[data-standings-card] tbody tr:nth-child(#{n} of :not([data-standing-detail]))"
      before = seen(row)
      find(row).hover
      assert_equal before, seen(row), "row #{n} keeps its stripe"
    end
  end

  test "the pairings' pod rows are plain rows on the graphite card, with a thin light edge" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
    visit play_pairings_path(tournament.slug)
    assert_selector "[data-pairing-table] .pod-rows > li", minimum: 2
    assert_equal seen("[data-pairing-table] .pod-rows > li:nth-of-type(1)"),
                 seen("[data-pairing-table] .pod-rows > li:nth-of-type(2)"), "no stripes"
    # A very thin light line around each table (an inset shadow of 1 px), so it stands off the page.
    card = "getComputedStyle(document.querySelector('[data-pairing-table]'))"
    assert_match(/rgba\(255, 255, 255, 0\.1\) 0px 0px 0px 1px inset/, page.evaluate_script("#{card}.boxShadow"))
  end

  test "a finished event's standings: the name sits close to the rank, the trophy after it in a light yellow" do
    tournament = finished_tournament
    visit play_standings_path(tournament.slug)
    assert_selector "[data-standings-card] [data-winner]"

    gap, after, colour = page.evaluate_script(<<~JS)
      (() => {
        const row = document.querySelector("[data-standings-card] tbody tr");
        const rank = row.querySelector("[data-final-position]").getBoundingClientRect();
        const name = row.querySelector("[data-player-path]");
        const cup = row.querySelector("[data-winner]");
        const rgb = getComputedStyle(cup.querySelector("svg, i, span")).color.match(/\\d+/g).map(Number);
        return [row.querySelector("[data-who]").getBoundingClientRect().left - rank.right,
                !!(name.compareDocumentPosition(cup) & Node.DOCUMENT_POSITION_FOLLOWING), rgb];
      })()
    JS
    assert_operator gap, :<=, 32, "the player block sits close to the rank (#{gap}px)"
    assert after, "the trophy comes after the name"
    assert_operator colour[0] - colour[2], :>=, 40, "the trophy is a light yellow (#{colour.inspect})"
    assert_operator colour.sum, :>=, 550, "a light yellow (#{colour.inspect})"
  end

  test "on a phone a finished event's name sits close to the rank" do
    tournament = finished_tournament
    use_phone_viewport
    visit play_standings_path(tournament.slug)
    assert_selector "[data-standings-card] [data-winner]"
    gap = page.evaluate_script(<<~JS)
      (() => {
        const row = document.querySelector("[data-standings-card] tbody tr");
        return row.querySelector("[data-who]").getBoundingClientRect().left -
               row.querySelector("[data-final-position]").getBoundingClientRect().right;
      })()
    JS
    assert_operator gap, :<=, 24, "on a phone the player block sits close to the rank (#{gap}px)"
    rank_end, player_start = page.evaluate_script(<<~JS)
      (() => {
        const rank = document.querySelector("[data-standings-card] thead th");
        const player = rank.nextElementSibling;
        const text = document.createRange();
        text.selectNodeContents(rank);
        return [text.getBoundingClientRect().right, player.getBoundingClientRect().left];
      })()
    JS
    assert_operator rank_end, :<=, player_start, "RANK does not run into PLAYER"
  end

  private

  def finished_tournament
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
    TournamentBuilder.play_round!(tournament, winners: { 1 => 0, 2 => 1 })
    EventParticipant.standings_for(tournament).each_with_index do |row, index|
      row.update_columns(final_position: index + 1) # rubocop:disable Rails/SkipsModelValidations
    end
    tournament.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations
    tournament
  end

  def assert_footer_at_the_bottom
    footer = "document.querySelector('[data-site-footer]').getBoundingClientRect().bottom"
    bottom, screen = page.evaluate_script("[#{footer} + scrollY, innerHeight]")
    assert_operator bottom, :>=, screen - 1, "the footer reaches the bottom of the screen"
  end
end
