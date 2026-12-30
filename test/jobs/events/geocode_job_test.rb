# frozen_string_literal: true

require "test_helper"

module Events
  class GeocodeJobTest < ActiveJob::TestCase
    test "successfully geocodes address and updates tournament location" do # rubocop:disable Metrics/BlockLength
      tournament = events(:small_tournament)
      tournament.update!(address: "Porto, Portugal")

      # Mock the Nominatim API response with exact parameters and headers
      stub_request(:get, "https://nominatim.openstreetmap.org/search")
        .with(
          query: { "limit" => "1", "format" => "jsonv2", "q" => "Porto, Portugal" },
          headers: {
            "User-Agent" => "Grindin Station webapp backend",
            "Referrer" => "https://grindin-station.example",
            "Content-Type" => "application/json; charset=UTF-8"
          }
        )
        .to_return(
          status: 200,
          body: JSON.generate([
                                {
                                  "lat" => "41.1579438",
                                  "lon" => "-8.6291053",
                                  "display_name" => "Porto, Portugal"
                                }
                              ]),
          headers: { "Content-Type" => "application/json" }
        )

      # Perform the job
      Events::GeocodeJob.perform_now(tournament)

      # Verify location was updated
      tournament.reload
      assert_not_nil tournament.location
      assert_in_delta 41.1579438, tournament.latitude, 0.001
      assert_in_delta(-8.6291053, tournament.longitude, 0.001)
    end

    test "handles empty geocoding response gracefully" do
      tournament = events(:small_tournament)
      tournament.update!(address: "Nonexistent Place, Nowhere")

      # Mock empty API response with exact parameters and headers
      stub_request(:get, "https://nominatim.openstreetmap.org/search")
        .with(
          query: { "limit" => "1", "format" => "jsonv2", "q" => "Nonexistent Place, Nowhere" },
          headers: {
            "User-Agent" => "Grindin Station webapp backend",
            "Referrer" => "https://grindin-station.example",
            "Content-Type" => "application/json; charset=UTF-8"
          }
        )
        .to_return(
          status: 200,
          body: JSON.generate([]),
          headers: { "Content-Type" => "application/json" }
        )

      stub_request(:get, "https://nominatim.openstreetmap.org/search")
        .with(query: { "limit" => "1", "format" => "jsonv2", "q" => "Nowhere" })
        .to_return(status: 200, body: JSON.generate([]))

      # Should not raise an error
      assert_nothing_raised do
        Events::GeocodeJob.perform_now(tournament)
      end

      # Location should remain nil
      tournament.reload
      assert_nil tournament.location
    end

    test "handles API errors gracefully" do
      tournament = events(:small_tournament)
      tournament.update!(address: "Some Address")

      # Mock API error with exact parameters and headers
      stub_request(:get, "https://nominatim.openstreetmap.org/search")
        .with(
          query: { "limit" => "1", "format" => "jsonv2", "q" => "Some Address" },
          headers: {
            "User-Agent" => "Grindin Station webapp backend",
            "Referrer" => "https://grindin-station.example",
            "Content-Type" => "application/json; charset=UTF-8"
          }
        )
        .to_return(status: 500, body: "Internal Server Error")

      cache = Rails.cache
      Rails.cache = ActiveSupport::Cache::MemoryStore.new
      assert_nothing_raised { Events::GeocodeJob.perform_now(tournament) }
      assert_nil tournament.reload.location_looked_at, "to be asked again later"

      # And the service is left alone for a while.
      assert_no_enqueued_jobs(only: Events::GeocodeJob) { Events::LocateMissingJob.perform_now }
      Events::GeocodeJob.perform_now(tournament)
      assert_requested :get, /nominatim/, times: 1
    ensure
      Rails.cache = cache
    end

    test "job is queued with correct arguments" do
      tournament = events(:small_tournament)

      assert_enqueued_with(job: Events::GeocodeJob, args: [tournament]) do
        Events::GeocodeJob.perform_later(tournament)
      end
    end

    test "job is queued with correct queue" do
      tournament = events(:small_tournament)

      assert_enqueued_with(job: Events::GeocodeJob, queue: "geocode") do
        Events::GeocodeJob.perform_later(tournament)
      end
    end
  end
end
