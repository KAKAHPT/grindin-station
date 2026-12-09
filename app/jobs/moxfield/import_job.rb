# frozen_string_literal: true

module Moxfield
  # Brings one deck over from Moxfield onto its target (a My decks Deck, or a registration a staff member entered).
  # One run at a time for the whole site, and Throttle spaces the requests by Moxfield.interval, so a registration
  # day with many players queues up instead of breaking Moxfield's one-request-a-second rule.
  class ImportJob < ApplicationJob
    queue_as :moxfield

    # Queue order (owner, 2026-12-09): a deck for an event first (a registration box, staff), then a new deck of My
    # decks, then a Refresh. Solid Queue takes the lowest number first, also among jobs waiting for the one slot.
    PRIORITIES = { event: 0, new_deck: 10, refresh: 20 }.freeze

    def self.enqueue(target, kind) = set(priority: PRIORITIES.fetch(kind)).perform_later(target)
    limits_concurrency to: 1, key: ->(*) { "moxfield" }, duration: 5.minutes

    retry_on Unavailable, attempts: 4, wait: :polynomially_longer do |job, _error|
      job.arguments.first.import_failed(:unavailable)
    end

    def perform(target)
      return target.import_failed(:unavailable) unless Moxfield.enabled? # never ask Moxfield without our key

      import(target)
    rescue Unreadable
      target.import_failed(:unreadable)
    rescue Unavailable
      Moxfield.mark_down!
      raise
    rescue StandardError => e # anything else: never leave the deck importing forever
      Rails.error.report(e, handled: true, context: { job: self.class.name })
      target.import_failed(:unavailable)
    end

    private

    def import(target)
      snapshot = Throttle.call { |go| Client.fetch(target.moxfield_id, before_send: go) }
      Moxfield.mark_up!
      target.apply_import(snapshot)
    end
  end
end
