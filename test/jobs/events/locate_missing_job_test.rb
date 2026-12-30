# frozen_string_literal: true

require "test_helper"

module Events
  # The events with no place on the map yet: those from before the town was looked for, and those whose look-up failed.
  class LocateMissingJobTest < ActiveJob::TestCase
    setup { Event.update_all(location_looked_at: Time.current) } # rubocop:disable Rails/SkipsModelValidations

    def waiting(name, **columns)
      event = events(name)
      event.update_columns(address: "Porto", location: nil, location_looked_at: nil, **columns) # rubocop:disable Rails/SkipsModelValidations
      event
    end

    test "asks for each one once, not for those online, without an address or already looked for" do
      missing = waiting(:small_tournament)
      waiting(:medium_tournament, address: " ")
      waiting(:medium_tournament_registration_open, location_looked_at: 1.day.ago)

      assert_enqueued_jobs(1, only: GeocodeJob) { LocateMissingJob.perform_now }
      assert_enqueued_with(job: GeocodeJob, args: [missing])
    end

    test "a place found before the look-up asked within the country is checked once too" do
      event = waiting(:small_tournament, location: latitude_point[:location])

      assert_enqueued_with(job: GeocodeJob, args: [event]) { LocateMissingJob.perform_now }
    end

    test "an answer is written down, found or not, so it is not asked again" do
      stub_request(:get, /nominatim/).to_return(status: 200, body: "[]")
      event = waiting(:small_tournament)

      GeocodeJob.perform_now(event)

      assert event.reload.location_looked_at
      assert_no_enqueued_jobs(only: GeocodeJob) { LocateMissingJob.perform_now }
    end

    test "a changed address leaves the old place at once and is looked for again" do
      event = events(:small_tournament)
      event.update_columns(address: "Porto", **latitude_point) # rubocop:disable Rails/SkipsModelValidations

      assert_enqueued_with(job: GeocodeJob) { event.reload.update!(address: "Coimbra") }

      assert_nil event.reload.location
      assert_nil event.location_looked_at
    end

    test "an answer that comes after the address changed again is thrown away" do
      event = waiting(:small_tournament)
      stub_request(:get, /nominatim/).to_return do
        Event.where(id: event.id).update_all(address: "Coimbra") # rubocop:disable Rails/SkipsModelValidations
        { status: 200, body: JSON.generate([{ "lat" => "41.1", "lon" => "-8.6", "addresstype" => "city" }]) }
      end

      GeocodeJob.perform_now(event)

      assert_nil event.reload.location
      assert_nil event.location_looked_at
    end

    private

    def latitude_point
      { location: RGeo::Geographic.spherical_factory(srid: 4326).point(-8.6, 41.1), location_looked_at: Time.current }
    end
  end
end
