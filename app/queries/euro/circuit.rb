# frozen_string_literal: true

module Euro
  # The circuit as the public sees it: the accepted events whose tournament is public, and the organizers who run
  # them. Requests on their way, declined ones and canceled tournaments never show.
  class Circuit
    Organizer = Struct.new(:role, :played, :to_come, :tickets, :next_event, keyword_init: true)

    def events
      @events ||=
        Event.in_circuit.accepted.includes(event: { event_organizer: :user }, role: :user)
          .reject { |entry| ::Event::HIDDEN_STATES.include?(entry.event.state) }
          .sort_by { |entry| entry.event.start_time }
    end

    def to_come = events.reject { |entry| entry.event.finished? }
    def played = events.select { |entry| entry.event.finished? }

    # Every TO with at least one event in the circuit, the busiest first.
    def organizers
      events.group_by(&:role).map { |role, entries| organizer(role, entries) }
        .sort_by { |row| [-(row.played + row.to_come), row.role.user.name] }
    end

    private

    def organizer(role, entries)
      coming = entries.reject { |entry| entry.event.finished? }
      Organizer.new(role: role, played: entries.size - coming.size, to_come: coming.size,
                    tickets: entries.sum(&:tickets), next_event: coming.first&.event)
    end
  end
end
