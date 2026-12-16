# frozen_string_literal: true

require "test_helper"

# The profile's figures (profiles/summary, in the head card) and the band under it (profiles/band: events per month
# with its legend and the feats, most played commanders), owner's design of 2026-12-16. One file for the one page part.
class ProfileSummaryTest < ActionView::TestCase # rubocop:disable Metrics/ClassLength
  test "the figures: events, W-L-D, win rate and conversion in one row, then wins, top 4 and other cuts" do
    render "profiles/summary", summary: Profiles::Summary.call([row])

    assert_select "[data-profile-summary]" do
      assert_select ".pf-stats-row [data-stat]", 4
      assert_select "[data-stat=events]", text: "1"
      assert_select "[data-stat=record]", text: "0-0-0"
      assert_select "[data-stat=win_rate]", text: "–"
      assert_select "[data-stat=conversion]", text: "0%"
      assert_select "[data-stat=top_cuts]", 0
      assert_select ".pf-medals .pf-ach", 3
      assert_select "[data-ach=wins]", text: "0"
      assert_select "[data-ach=top4]", text: "0"
      assert_select "[data-ach=cuts]", text: "0"
    end
  end

  test "no rows: both rates are a dash" do
    render "profiles/summary", summary: Profiles::Summary.call([])

    assert_select "[data-stat=win_rate]", text: "–"
    assert_select "[data-stat=conversion]", text: "–"
  end

  test "a row without games: no commanders" do
    render_band([row])

    assert_select "[data-profile-band] [data-commanders] p", text: "–"
  end

  # Owner's mock (2026-12-16): the top commander's events and win rate, the others' events and a win-rate bar.
  test "commanders: the top one with its art, events and win rate; the others with initials, events and a bar" do
    rows = [row(commander: "Kinnan", wins: 2, losses: 1), row(commander: "Kinnan", wins: 0, losses: 3, draws: 1),
            row(commander: "Tymna // Thrasios", wins: 1, losses: 3), row]
    art = CommanderArt.new(name_key: "kinnan", card_names: ["Kinnan, Bonder Prodigy"], artists: ["Jason Rainville"],
                           art_urls: ["https://cards.scryfall.io/art_crop/kinnan.jpg"], looked_up_at: Time.current)

    render_band(rows, commander_arts: { "Kinnan" => art, "Tymna // Thrasios" => nil })

    assert_select "[data-commanders-legend]", text: "events · wins"
    assert_select "[data-commander-main]", text: /Kinnan\s*2 events · 29% wins/
    assert_select "[data-commander-main] em", text: "29% wins"
    assert_select "[data-commander-main] [data-commander-art][title=?]", "Kinnan, Bonder Prodigy · Art: Jason Rainville"
    assert_select "[data-commander-main] img[src=?]", "https://cards.scryfall.io/art_crop/kinnan.jpg"
    assert_select "[data-commanders] li", 1
    assert_select "[data-commanders] li", text: %r{Tymna // Thrasios\s*1 ev\.\s*25%}
    assert_select "[data-commanders] li .pf-cmd-ini", text: "TT"
    assert_select "[data-commanders] li .pf-cmd-bar[style*=?]", "--w: 25%"
    assert_select "[data-profile-band] .text-accent", 0
  end

  test "a commander without a game shows a dash for its win rate" do
    render_band([row(commander: "Kinnan"), row(commander: "Tymna")])

    assert_select "[data-commander-main]", text: /Kinnan\s*1 event\s*\z/
    assert_select "[data-commanders] li", text: /Tymna\s*1 ev\.\s*–/
  end

  test "events per month: 12 months up to the newest event, one square per event, best result on top" do
    rows = [dated("2026-12-05", position: 1), dated("2026-12-20"), dated("2026-10-03", position: 3, cut: true),
            dated("2025-12-31"), dated("2026-01-10", cut: true)]

    render_band(rows)

    assert_select "[data-profile-months]:not(.hidden)"
    assert_select "[data-months-total]", text: "4 events in 12 months" # December 2025 is outside
    assert_select ".pf-month", 12
    assert_select ".pf-month:first-child .pf-month-name", text: "Jan"
    assert_select ".pf-month:first-child .pf-dot-cut", 1
    assert_select ".pf-month:last-child .pf-dot", 2
    assert_select ".pf-month:last-child .pf-dot:last-child.pf-dot-win[title=?]", "Event 2026-12-05"
    assert_select ".pf-month:nth-child(10) .pf-dot-top4", 1
    assert_select "[data-months-legend] li", 4
    assert_select "[data-months-legend] li:first-child", text: "Win"
    assert_select "[data-months-legend] li:last-child", text: "Played"
  end

  test "no events: the months are hidden" do
    render_band([])

    assert_select "[data-profile-months].hidden"
  end

  test "feats: hexagon stickers named in full, five in view and the rest behind a +N, locked ones marked" do
    rows = Array.new(12) { |i| dated(format("2026-%02d-10", i + 1), position: (1 if i < 2), cut: i.between?(3, 6)) }
    feats = Profiles::Feats.call(rows)

    render_band(rows, feats: { "tournament" => feats })

    assert_select "[data-feats][data-kind=tournament]:not([hidden])" do
      assert_select "li[data-feat]", feats.size
      assert_select "li[data-feat=cut_streak] button[aria-label=?]", "4 top cuts in a row"
      assert_select "li[data-feat=cut_streak] b", text: "4"
      assert_select "li[data-feat=month_streak] button[aria-label=?]", "12 months in a row playing"
      assert_select "li[data-feat=wins] button[aria-label=?]", "First win"
      assert_select "li[data-feat=events] button[aria-label=?]", "10 events"
      assert_select "li[data-feat=wins_next].pf-feat-locked button[aria-label=?]", "3 wins · 1 to go"
      assert_select "li[data-feat=events_next].pf-feat-locked button[aria-label=?]", "25 events · 13 to go"
      assert_select "li[data-feat]:not([data-feat-extra])", 5
      assert_select "button[data-feats-more][aria-expanded=false]", text: "+#{feats.size - 5}"
      assert_select "li[data-feat] svg", feats.size
    end
  end

  test "feats: the shown kind's block is open, the other kind's hidden; few feats need no +N" do
    feats = Profiles::Feats.call([dated("2026-01-10", position: 1)])

    render_band([], feats: { "tournament" => feats, "league" => feats }, kind: "league")

    assert_select "[data-feats][data-kind=league]:not([hidden])"
    assert_select "[data-feats][data-kind=tournament][hidden]"
    assert_select "button[data-feats-more]", 0
  end

  private

  Dated = Struct.new(:name, :start_time)

  # Rows without an event (the commander tests) feed the summary only; the months need a date.
  def render_band(rows, commander_arts: {}, feats: {}, kind: "tournament")
    render "profiles/band", summary: Profiles::Summary.call(rows), commander_arts: commander_arts,
                            rows: rows.select(&:event), feats: feats, kind: kind
  end

  def dated(day, position: nil, cut: false)
    row.with(event: Dated.new("Event #{day}", Time.zone.parse(day)), position: position, made_cut: cut)
  end

  def row(commander: nil, wins: 0, losses: 0, draws: 0)
    Profiles::History::Row.new(event: nil, position: nil, participants: 4, wins: wins, losses: losses, draws: draws,
                               seats: nil, decklist_visible: false, decklist: nil, games: wins + losses + draws,
                               made_cut: false, cut_size: nil, commander: commander, organizer_name: "",
                               format_line: "", season: nil, round_seats: nil, kind: "tournament", swiss_games: nil)
  end
end
