# frozen_string_literal: true

module Events
  # Admin → Events and Admin → Organizers, On the site (owner, 2026-12-25): off, the event or everything of the
  # organizer leaves the public lists and counts nowhere (Event.shown); on again, all of it is back as if it had never
  # left. What is stored added up (rankings, circuits' standings) is made again.
  module OnSite
    extend self

    def switch(record, on:)
      return if record.hidden_by_admin != on

      record.update_columns(hidden_by_admin: !on, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      event = record if record.is_a?(Event)
      Audit.record("#{event ? 'event' : 'organizer'}_#{on ? 'on' : 'off'}_site", subject: event || record.user,
                                                                                 event: event)
      count_again(event ? Event.where(id: event.id) : record.events)
    end

    def count_again(events)
      Rankings::RebuildJob.schedule!
      Circuit.where(id: events.select(:circuit_id)).find_each { |circuit| Circuits::UpdateStandingsJob.perform_later(circuit) }
    end
  end
end
