# frozen_string_literal: true

require "application_system_test_case"

# The Byes box wears the same tone as the tables beside it (owner, 2026-12-05): the same card grey, the same dark
# "Table N" band, the same thin light edge and the same striped rows, in the swiss pairings and in the top cut.
class ByesPodToneTest < ApplicationSystemTestCase
  test "in a swiss round the Byes box looks like a table" do
    tournament = TournamentBuilder.build(players: 5, organizer: event_organizers(:standard_organizer))
    tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true)

    visit play_pairings_path(tournament.slug)

    assert_same_tone
  end

  test "in the top cut the Byes box looks like a table" do
    tournament = TournamentBuilder.build(players: 32, organizer: event_organizers(:standard_organizer))
    tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 13) # rubocop:disable Rails/SkipsModelValidations
    tournament.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(tournament, winners: (1..8).index_with(0))
    tournament.rounds.create!(type: SingleEliminationRound, number: 2).update!(published: true)

    visit play_pairings_path(tournament.slug)

    assert_same_tone
  end

  private

  def assert_same_tone
    assert_selector "[data-byes]"
    assert_selector "[data-pairing-table]"
    %w[backgroundColor borderTopColor].each do |property|
      assert_equal style("[data-pairing-table]", property), style("[data-byes]", property), property
    end
    band = "backgroundColor"
    assert_equal style("[data-pairing-table] > .band", band), style("[data-byes] > .band", band)
    assert_equal style("[data-pairing-table] .pod-rows > li:not([data-winner])", "backgroundColor"),
                 style("[data-byes] li:nth-of-type(odd)", "backgroundColor")
  end

  def style(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
