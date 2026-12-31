# frozen_string_literal: true

require "test_helper"

module JudgeCalls
  # Who the Judge Center shows as watching a table: only at tables still being played, and only judges of the event.
  class DeskWatchingTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @first, @second = @round.pods.order(:number).to_a
      @judge = User.create!(name: "Ana", email_address: "ana@example.com", password: "password123")
      @staff = EventStaff.create!(event: @event, user: @judge, role: "judge")
      @mark = JudgeMarks::Watch.call(event: @event, pod: @first, judge: @judge)
    end

    test "the table and the judge each know of the other" do
      assert_equal [@mark], desk.watching(@first)
      assert_empty desk.watching(@second)
      assert_equal [@mark, nil], [desk.watch_of(@judge), desk.watch_of(users(:organizer_user))]
    end

    test "the table's result, or the round closing, ends it with nothing written" do
      Results::Apply.call(pod: @first, type: "Draw")

      assert_empty desk.watching(@first)
      assert_nil desk.watch_of(@judge)
      assert_nil @mark.reload.ended_at
    end

    test "somebody taken off the Staff, or no longer a judge, is not shown at the table" do
      @staff.update!(role: "scorekeeper")
      assert_empty desk.watching(@first)

      @staff.destroy!
      assert_empty desk.watching(@first)
    end

    private

    def desk = Desk.new(Event.find(@event.id))
  end
end
