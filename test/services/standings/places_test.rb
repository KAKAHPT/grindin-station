# frozen_string_literal: true

require "test_helper"

module Standings
  # The order behind the viewer's own "#place" line, kept between page views (general review, round 3).
  class PlacesTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(@event, winners: { 1 => 0, 2 => 0 })
      @cache = ActiveSupport::Cache::MemoryStore.new
    end

    def places = Places.call(Event.find(@event.id), cache: @cache)
    def order = Feeds::Standings.ranked(Event.find(@event.id)).map(&:id)

    # How many times the whole field was read.
    def field_loads(&block)
      count = 0
      counter = ->(*, payload) { count += 1 if payload[:sql].match?(/SELECT "event_participants"\.\* .*event_id/) }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
      count
    end

    test "the standings' own order, read once for everybody until something changes" do
      assert_equal order, places
      assert_equal(0, field_loads { 3.times { places } })
    end

    test "a report in the round being played keeps it; closing the round changes it" do
      places
      round = @event.rounds.create!(type: SwissRound, number: 2, published: true, started_at: Time.current)
      places
      round.pods.each { |pod| Results::Apply.call(pod: pod, type: "Win", winner: pod.event_participants.last) }

      assert_equal(0, field_loads { places })

      round.reload.update!(finished_at: Time.current)

      assert_equal order, places
    end

    test "a drop and a corrected result move it" do
      first = places.first
      EventParticipant.find(first).update!(dropped: true)

      assert_equal order, places
      assert_not_equal first, places.first

      pod = @event.rounds.first.pods.first
      Results::Apply.call(pod: pod, type: "Win", winner: pod.event_participants.last)

      assert_equal order, places
    end

    test "finished and reopened events" do
      places
      @event.reload.update!(state: :finished)
      Tournaments::FinishTournamentJob.perform_now(@event)

      assert_equal order, places

      @event.update_columns(state: Tournament.states.fetch("swiss")) # rubocop:disable Rails/SkipsModelValidations
      assert_equal order, places
    end
  end
end
