# frozen_string_literal: true

require "test_helper"

# The phone Menu bar's chip for a tournament (owner, 2026-12-12): only for a ranked player of a started tournament;
# the place is the latest snapshot's, the final position once finished, none while the standings are hidden.
class ViewerChipHelperTest < ActionView::TestCase
  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @entry = @tournament.event_participants.first
  end

  test "a running tournament gives the place after the latest closed round and the record" do
    StandingsSnapshot.create!(event: @tournament, event_participant: @entry, round_number: 1, rank: 5)
    StandingsSnapshot.create!(event: @tournament, event_participant: @entry, round_number: 2, rank: 2)

    chip = tournament_viewer_chip(@tournament, @entry)
    assert_equal 2, chip[:rank]
    assert_equal [0, 0, 0], chip.values_at(:wins, :losses, :draws)
  end

  test "no place before the first round closes, or while the organizer hides the standings" do
    assert_nil tournament_viewer_chip(@tournament, @entry)[:rank]

    StandingsSnapshot.create!(event: @tournament, event_participant: @entry, round_number: 1, rank: 4)
    @tournament.update_columns(hide_standings_until_finished: true) # rubocop:disable Rails/SkipsModelValidations
    assert_nil tournament_viewer_chip(@tournament, @entry)[:rank]
  end

  test "a finished tournament gives the final position" do
    @entry.update_columns(final_position: 7) # rubocop:disable Rails/SkipsModelValidations
    @tournament.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    assert_equal 7, tournament_viewer_chip(@tournament.reload, @entry.reload)[:rank]
  end

  test "nothing before the tournament starts, for a waiting-list entry or without an entry" do
    assert_nil tournament_viewer_chip(@tournament, nil)
    @entry.update_columns(waitlisted: true) # rubocop:disable Rails/SkipsModelValidations
    assert_nil tournament_viewer_chip(@tournament, @entry)
    @entry.update_columns(waitlisted: false) # rubocop:disable Rails/SkipsModelValidations
    @tournament.update_columns(state: Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations
    assert_nil tournament_viewer_chip(@tournament.reload, @entry)
  end
end
