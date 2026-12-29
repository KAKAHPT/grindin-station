# frozen_string_literal: true

module Events
  # Admin → Events and Admin → Organizers, On the site (2026-12-25): off, the event or everything of the
  # organizer leaves the public lists and counts nowhere (Event.shown); on again, all of it is back as if it had never
  # left. What is stored added up (rankings, circuits' standings) is made again.
  module OnSite
    extend self

    def switch(record, on:) # rubocop:disable Metrics/AbcSize
      return if record.hidden_by_admin != on

      record.update_columns(hidden_by_admin: !on, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      audit(record, on)
      one = record.is_a?(Event)
      events = one ? Event.where(id: record.id) : record.events
      # As a single event's switch does: who reads the API by what changed gets them again.
      events.update_all(updated_at: Time.current) if on && !one # rubocop:disable Rails/SkipsModelValidations
      # An organizer's own circuits too: what they count changes with them (Event.shown_in).
      count_again(events.where.not(circuit_id: nil).pluck(:circuit_id) | (one ? [] : record.circuits.ids))
      tell_followers(events) if on
    end

    private

    def audit(record, on)
      word = on ? "on" : "off"
      return Audit.record("event_#{word}_site", subject: record, event: record) if record.is_a?(Event)

      Audit.record("organizer_#{word}_site", subject: record.user)
    end

    def count_again(circuit_ids)
      Rankings::RebuildJob.schedule!
      Circuit.where(id: circuit_ids).find_each { |circuit| Circuits::UpdateStandingsJob.perform_later(circuit) }
    end

    # Of the events still open that they never heard of, the people who saved its circuit too.
    def tell_followers(events)
      events.where(followers_told_at: nil).or(events.where.not(circuit_id: nil)).find_each do |event|
        next unless event.open_to_everyone?

        Follows::NewEventJob.perform_later(event) if event.followers_told_at.nil? || Circuits::NewEvent.news?(event)
      end
    end
  end
end
