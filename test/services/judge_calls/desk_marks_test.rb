# frozen_string_literal: true

require "test_helper"

module JudgeCalls
  # The small marks beside each seated player in the Judge Center (2026-12-12) and the Latest notes list.
  class DeskMarksTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @first, @second = @event.event_participants.to_a
      @judge = users(:organizer_user)
    end

    test "notes are counted per player, table notes left out" do
      2.times { |i| JudgeNote.create!(event: @event, user: @judge, event_participant: @first, body: "n#{i}") }
      pod = @event.rounds.create!(type: SwissRound, number: 1).pods.first
      JudgeNote.create!(event: @event, user: @judge, pod: pod, body: "table")

      assert_equal({ @first.id => 2 }, Desk.new(@event).note_counts)
    end

    test "the latest deck check of each player decides its mark" do
      DeckCheck.create!(event: @event, user: @judge, event_participant: @first, outcome: "problem", body: "x",
                        created_at: 1.hour.ago)
      DeckCheck.create!(event: @event, user: @judge, event_participant: @first, outcome: "ok")
      DeckCheck.create!(event: @event, user: @judge, event_participant: @second, outcome: "problem", body: "y")

      assert_equal({ @first.id => "ok", @second.id => "problem" }, Desk.new(@event).check_outcomes)
    end

    test "the latest notes and checks, newest first, at most eight" do
      10.times do |i|
        JudgeNote.create!(event: @event, user: @judge, event_participant: @first, body: "n#{i}",
                          created_at: i.minutes.ago)
      end
      check = DeckCheck.create!(event: @event, user: @judge, event_participant: @second, outcome: "ok")

      latest = Desk.new(@event).latest_notes
      assert_equal 8, latest.size
      assert_equal [check, "n0"], [latest.first, latest.second.body]
    end
  end
end
