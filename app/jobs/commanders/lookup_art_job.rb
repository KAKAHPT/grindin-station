# frozen_string_literal: true

module Commanders
  # Looks up one typed commander name on Scryfall and keeps the result (art or "not found") in CommanderArt.
  # One lookup at a time, so Scryfall sees a gentle client.
  class LookupArtJob < ApplicationJob
    queue_as :default
    limits_concurrency key: ->(*) { "Commanders::LookupArtJob" }

    def perform(name)
      art = CommanderArt.find_or_initialize_by(name_key: CommanderArt.key_for(name))
      return if art.persisted? && !art.retry?

      found = ScryfallArt.call(name) || { card_names: [], art_urls: [], artists: [] }
      art.update!(**found, looked_up_at: Time.current)
    rescue ActiveRecord::RecordNotUnique
      nil # another lookup of the same name won
    end
  end
end
