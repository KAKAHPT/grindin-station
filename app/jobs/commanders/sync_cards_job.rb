# frozen_string_literal: true

module Commanders
  # Refreshes the list of commander cards from Scryfall (daily, and once when the list is still empty). New cards
  # are added; nothing is removed, so a name already chosen stays valid. A short answer is not trusted.
  class SyncCardsJob < ApplicationJob
    queue_as :default
    limits_concurrency key: ->(*) { "Commanders::SyncCardsJob" }
    MINIMUM = 500
    ATTEMPTS = 3

    # Scryfall now and then answers a page slowly (a Net::ReadTimeout at 04:15 on 2026-12-20): try again 5 minutes
    # later, three tries in all; only the last failure is raised and recorded on Admin's errors. Nothing is written
    # before every page has come, so a failed try changes nothing.
    retry_on(*ArtFile::NETWORK_ERRORS, Net::HTTPFatalError, wait: 5.minutes, attempts: ATTEMPTS)

    def perform(minimum: MINIMUM)
      names = ScryfallList.call
      return if names.size < minimum

      now = Time.current
      rows =
        names.map do |name|
          { name: name, name_key: CommanderCard.key_for(name), created_at: now, updated_at: now }
        end
      CommanderCard.insert_all(rows.uniq { |row| row[:name_key] }, unique_by: :name_key) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
