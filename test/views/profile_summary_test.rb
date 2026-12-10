# frozen_string_literal: true

require "test_helper"

class ProfileSummaryTest < ActionView::TestCase
  test "a row without games: win rate is a dash, conversion 0%, no commanders" do
    render "profiles/summary", summary: Profiles::Summary.call([row]), commander_arts: {}, rows: []

    assert_select "[data-profile-summary]" do
      assert_select "[data-stat=events]", text: "1"
      assert_select "[data-stat=top_cuts]", text: "0"
      assert_select "[data-stat=win_rate]", text: "–"
      assert_select "[data-stat=conversion]", text: "0%"
      assert_select "[data-ach=wins]", text: "0"
      assert_select "[data-ach=top4]", text: "0"
      assert_select "[data-ach=cuts]", text: "0"
      assert_select "[data-commanders] p", text: "–"
    end
  end

  test "no rows: both rates are a dash" do
    render "profiles/summary", summary: Profiles::Summary.call([]), commander_arts: {}, rows: []

    assert_select "[data-stat=win_rate]", text: "–"
    assert_select "[data-stat=conversion]", text: "–"
  end

  test "commanders: the most played in the band with its art, the others with initials when no art is known" do
    rows = [row(commander: "Kinnan"), row(commander: "Kinnan"), row(commander: "Tymna // Thrasios"), row]
    art = CommanderArt.new(name_key: "kinnan", card_names: ["Kinnan, Bonder Prodigy"], artists: ["Jason Rainville"],
                           art_urls: ["https://cards.scryfall.io/art_crop/kinnan.jpg"], looked_up_at: Time.current)

    render "profiles/summary", summary: Profiles::Summary.call(rows),
                               commander_arts: { "Kinnan" => art, "Tymna // Thrasios" => nil }, rows: []

    assert_select "[data-commander-main]", text: /Kinnan\s*2 · 50%/
    assert_select "[data-commander-main] [data-commander-art][title=?]", "Kinnan, Bonder Prodigy · Art: Jason Rainville"
    assert_select "[data-commander-main] img[src=?]", "https://cards.scryfall.io/art_crop/kinnan.jpg"
    assert_select "[data-commanders] li", 1
    assert_select "[data-commanders] li", text: %r{Tymna // Thrasios\s*1 · 25%}
    assert_select "[data-commanders] li .pf-cmd-ini", text: "TT"
    assert_select "[data-profile-summary] .text-accent", 0
  end

  test "events per month: 12 months up to the newest event, one dot per event, best result on top" do
    rows = [dated("2026-12-05", position: 1), dated("2026-12-20"), dated("2026-10-03", position: 3, cut: true),
            dated("2025-12-31"), dated("2026-01-10", cut: true)]

    render "profiles/summary", summary: Profiles::Summary.call(rows), commander_arts: {}, rows: rows

    assert_select "[data-profile-months]:not(.hidden)"
    assert_select "[data-months-total]", text: "4 events in 12 months" # December 2025 is outside
    assert_select ".pf-month", 12
    assert_select ".pf-month:first-child .pf-month-name", text: "Jan"
    assert_select ".pf-month:first-child .pf-dot-cut", 1
    assert_select ".pf-month:last-child .pf-dot", 2
    assert_select ".pf-month:last-child .pf-dot:last-child.pf-dot-win[title=?]", "Event 2026-12-05"
    assert_select ".pf-month:nth-child(10) .pf-dot-top4", 1
  end

  test "no events: the months are hidden" do
    render "profiles/summary", summary: Profiles::Summary.call([]), commander_arts: {}, rows: []

    assert_select "[data-profile-months].hidden"
  end

  private

  Dated = Struct.new(:name, :start_time)

  def dated(day, position: nil, cut: false)
    row.with(event: Dated.new("Event #{day}", Time.zone.parse(day)), position: position, made_cut: cut)
  end

  def row(commander: nil)
    Profiles::History::Row.new(event: nil, position: nil, participants: 4, wins: 0, losses: 0, draws: 0, seats: nil,
                               decklist_visible: false, decklist: nil, games: 0, made_cut: false, cut_size: nil,
                               commander: commander, organizer_name: "", format_line: "", season: nil,
                               round_seats: nil, kind: "tournament")
  end
end
