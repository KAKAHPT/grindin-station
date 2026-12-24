# frozen_string_literal: true

require "test_helper"

module Rounds
  class UndoTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(@event, winners: { 1 => 0, 2 => 0 })
      @round = @event.rounds.find_by(number: 2) || @event.rounds.create!(type: SwissRound, number: 2)
      TournamentBuilder.play_round!(@event, winners: { 1 => 0, 2 => 0 })
      @event = Tournament.find(@event.id)
      @round = @event.rounds.find_by(number: 2)
    end

    # Each correction of a closed round keeps the result it replaces. Without the one between them the first would be
    # a player's second current result, and the database gives the rows in any order.
    test "a round corrected twice after it closed goes, whatever the order of its rows" do
      correct_twice
      row_between_first
      @event.rounds.where("number > ?", 2).destroy_all
      Undo.call(@event, @event.rounds.reload.find_by(number: 2))

      assert_equal [1], @event.rounds.reload.map(&:number)
      assert_not Result.exists?(round_id: @round.id)
      assert_nil @event.rounds.first.finished_at
    end

    test "the same when a site admin finishes the event early" do
      correct_twice
      row_between_first
      @event.rounds.where("number > ?", 2).destroy_all
      @round.update_columns(finished_at: nil) # rubocop:disable Rails/SkipsModelValidations
      other = @round.pods.order(:number).last.seatings.first.event_participant_id
      Result.find_by(round_id: @round.id, event_participant_id: other).destroy! # a table without its whole result
      Events::Control.take(Tournament.find(@event.id), "close", by: users(:admin_user))

      assert_predicate @event.reload, :finished?
      assert_equal [1], @event.rounds.reload.map(&:number)
    end

    private

    def correct_twice
      pod = @round.pods.order(:number).first
      [1, 2].each do |seat|
        Results::Apply.call(pod: Pod.find(pod.id), type: "Win", winner: pod.seatings[seat].event_participant)
      end
    end

    def row_between_first
      rows = Result.where(round_id: @round.id).to_a
      replaced = rows.map(&:superseded_by_id)
      between, others = rows.partition { |row| row.superseded_by_id && replaced.include?(row.id) }

      assert_predicate between, :any?
      # The key between them is looked at when the transaction ends.
      Result.where(id: rows.map(&:id)).delete_all
      Result.insert_all!((between + others).map(&:attributes)) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
