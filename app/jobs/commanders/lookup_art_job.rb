# frozen_string_literal: true

module Commanders
  # Looks up one typed commander name on Scryfall and keeps the result (art or "not found") in CommanderArt.
  # One lookup at a time, so Scryfall sees a gentle client.
  class LookupArtJob < ApplicationJob
    queue_as :default
    limits_concurrency key: ->(*) { "Commanders::LookupArtJob" }
    ATTEMPTS = 3

    # Scryfall now and then answers slowly: asked again 5 minutes later, three times in all. Only the last failure is
    # raised and shown on Admin's errors.
    retry_on(*ArtFile::NETWORK_ERRORS, Net::HTTPFatalError, wait: 5.minutes, attempts: ATTEMPTS)

    def perform(name)
      art = CommanderArt.find_or_initialize_by(name_key: CommanderArt.key_for(name))
      return if art.persisted? && !art.retry?

      art.update!(**result(art, ScryfallArt.call(name)))
    rescue ActiveRecord::RecordNotUnique
      nil # another lookup of the same name won
    end

    private

    # What to keep: the card found, "not found", or only empty colours for an art kept before colours existed
    # whose second lookup finds nothing (it keeps its picture and is not asked again).
    def result(art, found)
      return found.merge(looked_up_at: Time.current) if found
      return { colors: [] } if art.found?

      { card_names: [], art_urls: [], artists: [], colors: [], looked_up_at: Time.current }
    end
  end
end
