# frozen_string_literal: true

module Euro
  # The circuit as the public sees it: the accepted events whose tournament is public, and the organizers who run
  # them. Requests on their way, declined ones and canceled tournaments never show. It may be narrowed to a country
  # and to one TO (the public page's filters); `all`, `tos` and `by_country` always read the whole circuit.
  class Circuit
    Organizer = Struct.new(:role, :played, :to_come, :tickets, :next_event, keyword_init: true)

    attr_reader :country

    def initialize(country: nil, role: nil)
      @country = country.to_s.upcase.presence
      @role_id = role.to_s.presence
    end

    def all
      @all ||=
        Event.in_circuit.accepted.includes(:event, role: %i[user event_organizer])
          .reject { |entry| hidden?(entry) }
          .sort_by { |entry| entry.event.start_time }
    end

    def events
      @events ||= all.select { |entry| (country.nil? || entry.country == country) && (role.nil? || entry.role == role) }
    end

    # The TO the list is narrowed to; an id that is no TO of the circuit is ignored.
    def role = @role ||= tos.find { |one| one.id == @role_id }
    def filtered? = country.present? || role.present?
    def unfiltered = filtered? ? self.class.new : self

    # Every TO with an event in the circuit, by name; [["ES", 3], ["PT", 2]]: its countries, the most events first.
    def tos = @tos ||= all.map(&:role).uniq.sort_by { |one| one.user.name.downcase }
    def by_country = all.map(&:country).tally.sort_by { |code, events| [-events, code] }

    def to_come = events.reject { |entry| entry.event.finished? }
    def played = events.select { |entry| entry.event.finished? }

    # Every TO with at least one event in the circuit, the busiest first.
    def organizers
      events.group_by(&:role).map { |role, entries| organizer(role, entries) }
        .sort_by { |row| [-(row.played + row.to_come), row.role.user.name] }
    end

    private

    # Not public: a hidden tournament, one an admin keeps off the site, or one still to finish of a suspended
    # organizer (as on the event lists).
    def hidden?(entry)
      ::Event::HIDDEN_STATES.include?(entry.event.state) || entry.event.hidden_by_admin ||
        entry.role.event_organizer&.hidden_by_admin? ||
        (!entry.event.finished? && entry.role.event_organizer&.suspended?)
    end

    def organizer(role, entries)
      coming = entries.reject { |entry| entry.event.finished? }
      Organizer.new(role: role, played: entries.size - coming.size, to_come: coming.size,
                    tickets: entries.sum(&:tickets), next_event: coming.first&.event)
    end
  end
end
