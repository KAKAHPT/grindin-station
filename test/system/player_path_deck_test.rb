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
      find("label[data-path-tab=deck]").click
      assert_selector "[data-path-deck] [data-deck-group=Creature]", text: "Thassa's Oracle"
      assert_no_selector "[data-path-games]", visible: :visible
    end
  end
end
