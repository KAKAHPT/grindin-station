# frozen_string_literal: true

require "test_helper"

module JudgeNotes
  class AddTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @pod = @event.rounds.create!(type: SwissRound, number: 1).pods.order(:number).last
      @participant = @pod.event_participants.first
      @judge = users(:organizer_user)
    end

    test "a note about a seated player keeps the round, the table and its author, is audited and refreshes" do
      refreshed = []
      LiveBroadcasts.define_singleton_method(:refresh_judge_center) { |event_id| refreshed << event_id }
      begin
        note = Add.call(event: @event, author: @judge, participant: @participant, pod: @pod, body: "Slow play warning")
      ensure
        LiveBroadcasts.singleton_class.send(:remove_method, :refresh_judge_center)
      end

      assert_equal [@event.id], refreshed

      assert_equal [1, @pod.number, @judge], [note.round_number, note.table_number, note.user]
      assert_equal @participant, note.event_participant
      assert AuditEvent.exists?(action: "judge_note_added", event: @event)
    end

    test "a table note has no player" do
      note = Add.call(event: @event, author: @judge, pod: @pod, body: "Shuffle check")

      assert_nil note.event_participant
      assert_equal @pod, note.pod
    end

    test "two judges writing at once both keep their note" do
      other = User.create!(name: "Second judge", email_address: "second-#{SecureRandom.hex(3)}@example.com",
                           password: "password123")
      threads =
        [@judge, other].map do |author|
          Thread.new do
            ActiveRecord::Base.connection_pool.with_connection do
              Add.call(event: @event, author: author, participant: @participant, pod: @pod,
                       body: "From #{author.name}")
            end
          end
        end
      threads.each(&:join)

      assert_equal 2, @event.judge_notes.count
    end

    test "an empty note is refused and nothing is audited" do
      assert_no_difference -> { AuditEvent.count } do
        assert_raises(ActiveRecord::RecordInvalid) do
          Add.call(event: @event, author: @judge, participant: @participant, body: " ")
        end
      end
    end
  end
end
