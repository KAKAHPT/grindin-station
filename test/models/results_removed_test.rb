# frozen_string_literal: true

require "test_helper"

# A table of a closed round corrected twice keeps, for each seat, a chain of rows (first -> second -> current) of which
# only the last is current. Everything that removes a round, an event or an entry removes the whole chain, in whatever
# order the database hands the rows over.
class ResultsRemovedTest < ActiveSupport::TestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @round = @event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(@event, winners: { 1 => 0 })
    pod = @round.reload.pods.first
    @entry, other = pod.seatings.map(&:event_participant)
    [other, @entry].each { |winner| Results::Apply.call(pod: pod.reload, type: "Win", winner: winner) }
  end

  # The rows of a chain, first written first.
  def chain(entry)
    rows = Result.where(round: @round, event_participant: entry).index_by(&:superseded_by_id)
    current = rows.fetch(nil)
    second = rows.fetch(current.id)
    [rows.fetch(second.id), second, current]
  end

  # Runs the block once for each order the three rows of a seat can come in, each time undone.
  def in_every_order
    [0, 1, 2].permutation do |order|
      Result.transaction(requires_new: true) do
        yield @event.event_participants.map { |entry| chain(entry).values_at(*order) }
        raise ActiveRecord::Rollback
      end
    end
  end

  def hand_over(owner, rows) = owner.association(:all_results).target = rows

  test "each seat of a table corrected twice has three rows and one is current" do
    assert_equal 12, @round.all_results.count
    assert_equal 4, @round.results.count
  end

  test "a round goes with all its corrections" do
    in_every_order do |chains|
      round = Round.find(@round.id)
      hand_over(round, chains.flatten)
      round.destroy!

      assert_not Result.exists?(round_id: @round.id)
    end
  end

  test "an event goes with all its corrections" do
    in_every_order do |chains|
      event = Tournament.find(@event.id)
      hand_over(event.rounds.load.first, chains.flatten)
      event.destroy!

      assert_not Result.exists?(round_id: @round.id)
    end
  end

  test "an entry goes with all its corrections and leaves the others theirs" do
    in_every_order do |chains|
      entry = EventParticipant.find(@entry.id)
      hand_over(entry, chains.find { |rows| rows.first.event_participant_id == entry.id })
      entry.destroy!

      assert_equal 9, @round.all_results.count
      assert_equal 3, @round.results.count
    end
  end
end
