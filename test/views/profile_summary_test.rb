# frozen_string_literal: true

require "test_helper"

class ProfileSummaryTest < ActionView::TestCase
  test "a row without games: win rate is a dash, conversion 0%, no commanders" do
    render "profiles/summary", summary: Profiles::Summary.call([row]), commander_arts: {}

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
    render "profiles/summary", summary: Profiles::Summary.call([]), commander_arts: {}

    assert_select "[data-stat=win_rate]", text: "–"
    assert_select "[data-stat=conversion]", text: "–"
  end

  test "commanders: the most played in the band with its art, the others with initials when no art is known" do
    rows = [row(commander: "Kinnan"), row(commander: "Kinnan"), row(commander: "Tymna // Thrasios"), row]
    art = CommanderArt.new(name_key: "kinnan", card_names: ["Kinnan, Bonder Prodigy"], artists: ["Jason Rainville"],
                           art_urls: ["https://cards.scryfall.io/art_crop/kinnan.jpg"], looked_up_at: Time.current)

    render "profiles/summary", summary: Profiles::Summary.call(rows),
                               commander_arts: { "Kinnan" => art, "Tymna // Thrasios" => nil }

    assert_select "[data-commander-main]", text: /Kinnan\s*2 · 50%/
    assert_select "[data-commander-main] [data-commander-art][title=?]", "Kinnan, Bonder Prodigy · Art: Jason Rainville"
    assert_select "[data-commander-main] img[src=?]", "https://cards.scryfall.io/art_crop/kinnan.jpg"
    assert_select "[data-commanders] li", 1
    assert_select "[data-commanders] li", text: %r{Tymna // Thrasios\s*1 · 25%}
    assert_select "[data-commanders] li .pf-cmd-ini", text: "TT"
    assert_select "[data-profile-summary] .text-accent", 0
  end

  private

  def row(commander: nil)
    Profiles::History::Row.new(event: nil, position: nil, participants: 4, wins: 0, losses: 0, draws: 0, seats: nil,
                               decklist_visible: false, decklist: nil, games: 0, made_cut: false, cut_size: nil,
                               commander: commander, organizer_name: "", format_line: "", season: nil,
                               round_seats: nil)
  end
end
