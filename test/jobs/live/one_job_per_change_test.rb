# frozen_string_literal: true

require "test_helper"

module Live
  # One change, one job (general review, round 3): a big round must not flood the workers.
  class OneJobPerChangeTest < ActiveJob::TestCase
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1, published: true, started_at: Time.current)
      @pod = @round.pods.order(:number).first
      clear_enqueued_jobs
    end

    test "a result for four players pushes its table once" do
      assert_enqueued_jobs(1, only: BroadcastPodJob) do
        Results::Apply.call(pod: @pod, type: "Win", winner: @pod.event_participants.first)
      end
      assert_enqueued_with(job: BroadcastPodJob, args: [{ pod_id: @pod.id, refresh: true, request_id: nil }])
    end

    test "a corrected result pushes its table once, and only once it is saved" do
      Results::Apply.call(pod: @pod, type: "Draw")
      @round.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      clear_enqueued_jobs

      Result.transaction do
        Results::Apply.call(pod: @pod.reload, type: "Win", winner: @pod.event_participants.first)

        assert_no_enqueued_jobs(only: BroadcastPodJob)
      end
      assert_enqueued_jobs 1, only: BroadcastPodJob
    end

    test "publishing a round writes the notices at once, after the tables are on their way" do
      @round.update_columns(published: false) # rubocop:disable Rails/SkipsModelValidations
      inserts = 0
      counter = ->(*, payload) { inserts += 1 if payload[:sql].start_with?("INSERT INTO \"notifications\"") }

      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { @round.reload.publish! }

      assert_equal 1, inserts
      assert_equal 8, Notification.where(kind: "round_published", subject: @round).count
      jobs = enqueued_jobs.pluck("job_class")

      assert_equal 1, jobs.count("Notifications::BroadcastCountJob")
      assert_operator jobs.index("Live::BroadcastRoundJob"), :<, jobs.index("Notifications::BroadcastCountJob")
    end

    test "notices written in a transaction ring only once it is saved" do
      user = users(:organizer_user)
      Notification.transaction do
        Notify.create_for([user.id, user.id, nil], kind: "round_published", subject: @round)

        assert_no_enqueued_jobs(only: Notifications::BroadcastCountJob)
      end
      assert_enqueued_with(job: Notifications::BroadcastCountJob, args: [[user.id]])
      assert_empty Notify.create_for([], kind: "round_published", subject: @round)
    end

    test "a refresh that could not be queued does not hold back the next one" do
      cache = ActiveSupport::Cache::MemoryStore.new
      RefreshPublicJob.define_singleton_method(:set) { |**| raise "queue down" }
      assert_raises(RuntimeError) { RefreshPublicJob.schedule!(@event.id, "pairings", cache: cache) }
      RefreshPublicJob.singleton_class.remove_method(:set)

      assert_enqueued_jobs(1, only: RefreshPublicJob) do
        RefreshPublicJob.schedule!(@event.id, "pairings", cache: cache)
      end
    end

    test "a table's change refreshes the Judge Centers too, a few seconds later" do
      assert_enqueued_with(job: RefreshPublicJob, args: [@event.id, "judges"]) do
        BroadcastPodJob.perform_now(pod_id: @pod.id)
      end
      assert_enqueued_jobs(I18n.available_locales.size, only: Turbo::Streams::BroadcastStreamJob) do
        RefreshPublicJob.perform_now(@event.id, "judges")
      end
    end

    test "reports at many tables ask the public pages to refresh once" do
      cache = ActiveSupport::Cache::MemoryStore.new
      jobs = @round.pods.map { |pod| -> { RefreshPublicJob.schedule!(pod.round.event_id, "pairings", cache: cache) } }

      assert_enqueued_jobs(1, only: RefreshPublicJob) { jobs.each(&:call) }
      assert_enqueued_jobs(1, only: RefreshPublicJob) do
        RefreshPublicJob.schedule!(@event.id, "standings", cache: cache)
      end

      cache.delete(RefreshPublicJob.key(@event.id, "pairings"))
      assert_enqueued_jobs(1, only: RefreshPublicJob) { jobs.each(&:call) }
    end
  end
end
