# frozen_string_literal: true

require "test_helper"

module NoInternet
  # The laptop's side of it is compared after every action in test/offline/engine_equals_site_test.rb.
  class FingerprintTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                       state: :registration_closed)
      @event.update!(state: "swiss")
      @round = @event.rounds.first
    end

    test "it changes with what the pairing depends on" do
      codes = [Fingerprint.of(@event)]
      changed =
        lambda do |&change|
          change.call
          codes << Fingerprint.of(@event)
          assert_equal codes.uniq, codes
        end
      changed.call { @round.update!(published: true) }
      changed.call { @round.update!(started_at: Time.current) }
      changed.call { Events::SubmitResultJob.perform_now(type: "Draw", event_participant: nil, round: @round, pod: @round.pods.first) }
      changed.call { swap_two_seats }
      changed.call { @event.event_participants.first.update!(fixed_table: 2) }
      changed.call { Registrations::Drop.call(participant: @event.event_participants.last, by: nil) }
      changed.call { @event.update_columns(seed: @event.seed + 1) } # rubocop:disable Rails/SkipsModelValidations
    end

    test "it does not change with the rest: names, dates, a report nobody confirmed, the waiting list" do
      before = Fingerprint.of(@event)
      @event.event_participants.first.player.user.update!(name: "Another Name")
      @event.update!(name: "Another event", end_time: 3.days.from_now)
      @round.pods.first.update!(pending_result: { "type" => "Draw" }, extra_time: 10)
      waiting = @event.event_participants.create!(player_name: "Waiting", accepted_terms: true, waitlisted: true)
      Registrations::Drop.call(participant: waiting, by: nil)

      assert_equal before, Fingerprint.of(@event)
    end

    test "six questions to the database, whatever the size" do
      Fingerprint.of(@event)
      assert_queries_count(6) { Fingerprint.of(@event) }
    end

    test "a result replaced by a correction does not count, the new one does" do
      pod = @round.pods.first
      first, second = pod.event_participants.to_a
      win = ->(winner) { Events::SubmitResultJob.perform_now(type: "Win", event_participant: winner, round: @round, pod: pod) }
      win.call(first)
      @round.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      before = Fingerprint.of(@event)
      win.call(second)
      assert_equal "Win", Fingerprint.data(@event)["rounds"][0]["results"][second.id]
      win.call(first)

      assert_equal before, Fingerprint.of(@event)
    end

    private

    def swap_two_seats
      one, two = @round.pods.first.seatings.first(2)
      ids = [two, one].map(&:event_participant_id)
      [one, two].zip(ids).each { |seating, id| seating.update!(event_participant_id: id) }
    end
  end
end
