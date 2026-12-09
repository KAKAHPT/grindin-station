# frozen_string_literal: true

module Moxfield
  # Brings one deck over from Moxfield onto its target (a My decks Deck, or a registration a staff member entered).
  # One run at a time for the whole site, and Throttle spaces the requests by Moxfield.interval, so a registration
  # day with many players queues up instead of breaking Moxfield's one-request-a-second rule.
  class ImportJob < ApplicationJob
    queue_as :moxfield
    limits_concurrency to: 1, key: ->(*) { "moxfield" }, duration: 5.minutes

    retry_on Unavailable, attempts: 4, wait: :polynomially_longer do |job, _error|
      job.arguments.first.import_failed(:unavailable)
    end

    def perform(target)
      return target.import_failed(:unavailable) unless Moxfield.enabled? # never ask Moxfield without our key

      snapshot = Throttle.call { Client.fetch(target.moxfield_id) }
      target.apply_import(snapshot)
    rescue Unreadable
      target.import_failed(:unreadable)
    end
  end
end
