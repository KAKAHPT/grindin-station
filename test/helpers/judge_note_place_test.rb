# frozen_string_literal: true

require "test_helper"

# Where a note was written, as the Judge Center shows it: a swiss table by its round, a cut table by the cut's name.
class JudgeNotePlaceTest < ActionView::TestCase
  include JudgeCenterHelper

  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @event.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
  end

  test "a swiss table reads round and table" do
    pod = @event.rounds.create!(type: SwissRound, number: 1).pods.order(:number).first
    note = JudgeNote.new(pod: pod, round_number: 1, table_number: pod.number)

    assert_equal ["Round 1", "Table #{pod.number}"], judge_note_place(note)
  end

  test "a cut table reads the cut's name, not a round number" do
    cut = @event.rounds.create!(type: SingleEliminationRound, number: 2)
    pod = cut.pods.find_by(number: 1) || cut.pods.create!(number: 1)
    note = JudgeNote.new(pod: pod, round_number: 2, table_number: 1)

    assert_equal [cut.display_name, "Table 1"], judge_note_place(note)
    assert_not_equal "Round 2", judge_note_place(note).first
  end
end
