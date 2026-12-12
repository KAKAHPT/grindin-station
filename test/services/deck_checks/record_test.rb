# frozen_string_literal: true

require "test_helper"

module DeckChecks
  class RecordTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @pod = @event.rounds.create!(type: SwissRound, number: 1).pods.first
      @participant = @pod.event_participants.first
      @judge = users(:organizer_user)
    end

    test "an all-good check is saved with the table and the time it started" do
      started = 4.minutes.ago.change(usec: 0)
      check = Record.call(event: @event, judge: @judge, participant: @participant, pod: @pod, outcome: "ok",
                          body: "", started_at: started)

      assert check.ok?
      assert_equal [1, @pod.number, started], [check.round_number, check.table_number, check.started_at]
      assert_nil check.body
      assert AuditEvent.exists?(action: "deck_check_recorded", event: @event)
    end

    test "a start in the future or more than a day ago is not kept" do
      check = Record.call(event: @event, judge: @judge, participant: @participant, pod: nil, outcome: "ok",
                          body: nil, started_at: 2.days.ago)

      assert_nil check.started_at
    end

    test "a problem without a text is refused" do
      assert_raises(ActiveRecord::RecordInvalid) do
        Record.call(event: @event, judge: @judge, participant: @participant, pod: @pod, outcome: "problem",
                    body: " ", started_at: nil)
      end
      assert_equal 0, DeckCheck.count
    end
  end
end
