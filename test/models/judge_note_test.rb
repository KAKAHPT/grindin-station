# frozen_string_literal: true

require "test_helper"

class JudgeNoteTest < ActiveSupport::TestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @participant = @event.event_participants.first
    @judge = users(:organizer_user)
  end

  test "a note about a player keeps its text, author and event" do
    note = JudgeNote.create!(event: @event, user: @judge, event_participant: @participant, body: "  Asked twice.  ")

    assert_equal "Asked twice.", note.body
    assert_includes @event.judge_notes, note
    assert_includes @participant.judge_notes, note
  end

  test "a note needs a player or a table and some text" do
    assert_not JudgeNote.new(event: @event, user: @judge, body: "Nobody").valid?
    assert_not JudgeNote.new(event: @event, user: @judge, event_participant: @participant, body: "  ").valid?
    assert_not JudgeNote.new(event: @event, user: @judge, event_participant: @participant, body: "a" * 1001).valid?
  end

  test "a player or a table of another event is refused" do
    other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    pod = other.rounds.create!(type: SwissRound, number: 1).pods.first

    assert_not JudgeNote.new(event: @event, user: @judge, event_participant: other.event_participants.first,
                             body: "x").valid?
    assert_not JudgeNote.new(event: @event, user: @judge, pod: pod, body: "x").valid?
  end

  test "a table note outlives its table: the round and table numbers stay" do
    pod = @event.rounds.create!(type: SwissRound, number: 1).pods.first
    note = JudgeNote.create!(event: @event, user: @judge, pod: pod, round_number: 1, table_number: pod.number,
                             body: "Noisy table")
    Seating.where(pod: pod).delete_all
    pod.delete

    assert_nil note.reload.pod_id
    assert_equal [1, 1], [note.round_number, note.table_number]
  end
end
