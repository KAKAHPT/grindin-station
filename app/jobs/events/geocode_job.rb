# frozen_string_literal: true

module Events
  # Puts an event's address on the map (Events::Place), found or not, unless the address changed meanwhile: that change
  # asked for its own look-up. While the service is down nothing is written, and LocateMissingJob asks again later.
  class GeocodeJob < ApplicationJob
    queue_as :geocode
    limits_concurrency key: ->(_) { "GeocodeJob" }
    self.enqueue_after_transaction_commit = true # a worker must see the address that asked for it

    def perform(event)
      return if Place.down?

      locate(event, **event.slice(:address, :country).symbolize_keys)
    rescue Place::Unavailable => e
      Place.down!
      Rails.error.report(e, handled: true, context: { job: self.class.name })
    end

    private

    # Nothing else of the event changes, and an older event need not be valid today.
    def locate(event, address:, country:)
      place = Place.new(address, country, pause: Rails.env.test? ? 0 : 1.1).point
      Event.where(id: event.id, address: address, country: country)
        .update_all(location: place, location_looked_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
