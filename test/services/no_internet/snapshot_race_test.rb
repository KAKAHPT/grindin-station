# frozen_string_literal: true

require "test_helper"

module NoInternet
  # A result written while a copy is being made: the copy is the tournament from before it, whole, and its code fits it.
  # The other person is another connection, so nothing is wrapped in a transaction; the test removes what it made.
  class SnapshotRaceTest < ActiveSupport::TestCase
    self.use_transactional_tests = false

    # What happens once, right after the code of an event was asked for.
    module AfterIt
      mattr_accessor :work

      def of(event)
        super.tap do
          work = AfterIt.work
          AfterIt.work = nil
          work&.call
        end
      end
    end

    setup do
      @started = Time.current
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      round = @event.rounds.create!(type: SwissRound, number: 1)
      round.update_columns(published: true, started_at: 5.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
      @pod = round.pods.order(:number).first
    end

    teardown do
      players = Player.where(id: @event.event_participants.map(&:player_id)).to_a
      remove_notes
      @event.reload.destroy!
      players.each { |player| player.user ? player.user.destroy! : player.destroy! }
      remove_notes
    end

    test "a result between two of its questions is not half in it" do
      before = Fingerprint.of(@event)
      copy = with_a_result_after_the_first_question { Snapshot.build(@event) }

      assert_equal 4, @pod.round.results.count, "nobody wrote anything meanwhile"
      assert_equal before, copy["fingerprint"]
      assert_empty copy["rounds"].sole["results"]
      assert_equal Fingerprint.of(@event), Snapshot.build(@event)["fingerprint"]
    end

    private

    # The first question is the code; the result comes from somebody else's connection before the next one.
    def with_a_result_after_the_first_question
      Fingerprint.singleton_class.prepend(AfterIt)
      AfterIt.work = -> { Thread.new { ActiveRecord::Base.with_connection { give_a_result } }.join }
      yield
    ensure
      AfterIt.work = nil
    end

    def give_a_result = Results::Apply.call(pod: Pod.find(@pod.id), type: "Draw", winner: nil, by: nil)
    def remove_notes = [Notification, AuditEvent].each { |model| model.where(created_at: @started..).delete_all }
  end
end
