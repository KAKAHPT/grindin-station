# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-24: things that jumped. The player's window opened as a strip and grew, the search moved between
# Pairings and Standings, and the profile and the Metagame tab came whole and then shrank.
class NothingJumpsTest < ApplicationSystemTestCase
  BOX = "(({ left, top, width }) => [left, top, width].map(Math.round))" \
        "(document.querySelector('%s').getBoundingClientRect())"

  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @event.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    @event.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.hour.ago)
    TournamentBuilder.play_round!(@event, winners: { 1 => 0, 2 => 0 })
  end

  test "the search stays in the same place on Pairings and on Standings" do
    visit play_pairings_path(@event.slug)
    pairings = page.evaluate_script(format(BOX, "[data-pairings-search]"))
    visit play_standings_path(@event.slug)

    assert_equal pairings, page.evaluate_script(format(BOX, "[data-standings-search] label"))
  end

  test "a player's window opens at its size, before the path arrives" do
    visit play_standings_path(@event.slug)
    heights = page.evaluate_script(<<~JS)
      (() => {
        const dialog = document.querySelector("[data-player-path-dialog]");
        dialog.showModal();
        return [dialog.getBoundingClientRect().height, Math.min(710, innerHeight - 80)].map(Math.round);
      })()
    JS

    assert_equal heights.last, heights.first
  end

  test "only Top cut shows on the Metagame tab until its script takes over" do
    @event.event_participants.order(:id).each_with_index { |entry, i| entry.update_columns(final_position: i + 1) } # rubocop:disable Rails/SkipsModelValidations
    @event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    visit play_metagame_path(@event.slug)
    assert_selector ".mg[data-ready]"

    shown = page.evaluate_script(<<~JS)
      (() => {
        document.querySelector(".mg").removeAttribute("data-ready");
        const panels = [...document.querySelectorAll("[data-meta-panel]")];
        panels.forEach((panel) => { panel.hidden = false; });
        return panels.filter((panel) => panel.offsetHeight > 0).map((panel) => panel.dataset.metaPanel);
      })()
    JS

    assert_equal ["top"], shown
  end
end
