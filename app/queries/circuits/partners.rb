# frozen_string_literal: true

module Circuits
  # Who organizes a circuit (owner, 2026-12-20): its host (the circuit's organizer) first, then its partners: every
  # approved organizer account (not suspended, its person not removed) that owns one of the given events, is on
  # one's Staff with the organizer role or accepted to organize one with its owner (EventCollaboration). A person on
  # the Staff without an organizer account, judges, scorekeepers and casters never count. Partners come by their
  # next event still to play or being played, soonest first, then by name.
  # The events are the ones the circuit page lists; the pictures load with the organizers, in a fixed number of
  # queries.
  class Partners
    Entry =
      Data.define(:organizer, :host, :events) do
        delegate :name, to: :organizer
        delegate :picture, to: :organizer
        def handle = organizer.user&.handle
        def next_event = events.select { |event| event.end_time&.future? && !event.finished? }.min_by(&:start_time)
      end

    def initialize(circuit, events)
      @circuit = circuit
      @events = events
    end

    def entries = @entries ||= [host_entry, *partners].compact
    def partners = @partners ||= build_partners
    def any_partner? = partners.any?

    private

    def host = @circuit.event_organizer

    def host_entry
      return if host.nil?

      Entry.new(organizer: host, host: true, events: events_of(host.id))
    end

    def build_partners
      ids = event_ids_by_organizer.keys - [host&.id]
      return [] if ids.empty?

      organizers = EventOrganizer.joins(:user).where(id: ids, suspended_at: nil, users: { anonymized_at: nil })
        .preload(logo_attachment: :blob, user: { avatar_attachment: :blob })
      organizers.map { |organizer| Entry.new(organizer: organizer, host: false, events: events_of(organizer.id)) }
        .sort_by { |entry| order(entry) }
    end

    def order(entry)
      upcoming = entry.next_event
      [upcoming ? 0 : 1, upcoming&.start_time || Time.zone.at(0), entry.name.to_s.downcase]
    end

    def events_of(organizer_id)
      ids = event_ids_by_organizer.fetch(organizer_id, [])
      @events.select { |event| ids.include?(event.id) }
    end

    # [organizer id, event id] for the Staff's organizers and the accepted collaborations of the given events.
    def staff_and_collab_pairs
      ids = @events.map(&:id)
      EventStaff.where(event_id: ids, role: "organizer").joins(user: :event_organizer)
        .pluck("event_organizers.id", :event_id) +
        EventCollaboration.accepted.where(event_id: ids).pluck(:event_organizer_id, :event_id)
    end

    # organizer id => the given events they own or staff as an organizer.
    def event_ids_by_organizer
      @event_ids_by_organizer ||=
        begin
          pairs = @events.map { |event| [event.event_organizer_id, event.id] }
          pairs += staff_and_collab_pairs
          pairs.uniq.group_by(&:first).transform_values { |rows| rows.map(&:last) }
        end
    end
  end
end
