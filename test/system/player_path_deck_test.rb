# frozen_string_literal: true

require "application_system_test_case"

class PlayerPathDeckTest < ApplicationSystemTestCase
  test "open a name in the final standings, switch to Deck and see the list by type" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 1.hour.ago)
    TournamentBuilder.play_round!(tournament, winners: { 1 => 0, 2 => :draw })
    player = round.pods.find_by!(number: 1).seatings.order(:order).first.event_participant
    player.update_columns(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg", # rubocop:disable Rails/SkipsModelValidations
                          deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 2.days.ago)
    tournament.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations

    visit play_standings_path(tournament.slug)
    find("a[data-player-path][href$='#{player.id}']", match: :first).click
    within "dialog[data-player-path-dialog]" do
      assert_selector "[data-path-games]", visible: :visible
      assert_no_selector "[data-path-deck]", visible: :visible
      # Owner, 2026-12-09: a worked switch, two equal halves with an icon each, the chosen one dark on a white pill.
      # New look (owner's pick D, 2026-12-12): a glass switch, the chosen half white on a grey pill.
      assert_selector "[data-path-switch] label svg", count: 2
      assert_switch_on "games"
      find("label[data-path-tab=deck]").click
      assert_selector "[data-path-deck] [data-deck-group=Creature]", text: "Thassa's Oracle"
      assert_no_selector "[data-path-games]", visible: :visible
      assert_switch_on "deck"
    end
  end

  private

  def tab_colour(name)
    evaluate_script("getComputedStyle(document.querySelector('label[data-path-tab=#{name}]')).color")
  end

  def assert_switch_on(tab)
    # The colours ease for 0.2 s: wait until they settle.
    page.document.synchronize(2) { raise Capybara::ExpectationNotMet unless tab_colour(tab) == "rgb(255, 255, 255)" }
    assert_equal "rgb(221, 225, 230)", tab_colour(tab == "deck" ? "games" : "deck")
    assert_switch_shape
  end

  # Two equal halves, small and on the left of the dialog.
  def assert_switch_shape
    widths = evaluate_script("[...document.querySelectorAll('[data-path-switch] label')].map((l) => l.offsetWidth)")
    assert_in_delta widths.first, widths.last, 1, "two equal halves"
    left, width = evaluate_script("(() => { const s = document.querySelector('[data-path-switch]')" \
                                  ".getBoundingClientRect(); const d = document.querySelector(" \
                                  "'[data-player-path-dialog]').getBoundingClientRect(); " \
                                  "return [Math.round(s.left - d.left), Math.round(s.width)]; })()")
    assert_operator left, :<=, 20, "on the left"
    assert_operator width, :<=, 240, "small, not across the dialog"
  end
end
