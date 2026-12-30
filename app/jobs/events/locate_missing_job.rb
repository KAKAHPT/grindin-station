# frozen_string_literal: true

module Events
  # The events whose address was never looked for as Events::Place does, a few at a time: those from before it, and
  # those whose question got no answer (GeocodeJob writes down every answer, found or not).
  class LocateMissingJob < ApplicationJob
    AT_ONCE = 20

    def perform
      return if Place.down?

      # The test site runs at the same minute from the same address: its questions wait for the real site's.
      job = GeocodeJob.set(wait: Staging.on? ? 20.minutes : 0)
      Event.where(location_looked_at: nil, online: false).where("events.address ~ '\\S'")
        .order(start_time: :desc).limit(AT_ONCE).each { |event| job.perform_later(event) }
    end
  end
end
