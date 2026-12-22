# frozen_string_literal: true

module Exports
  # The Organizer mode dashboard's Export (owner, 2026-12-16): one line per event the viewer runs or works, as the
  # table shows it: name, kind, start and end (blank while the date is to be announced), place, players entered, the
  # player limit, waiting, state, and the time zone of its start and end. No e-mail.
  class DashboardEvents
    HEADERS = ["Name", "Type", "Start", "End", "Place", "Players", "Limit", "Waiting", "State", "Time zone"].freeze

    def initialize(events, enrolled:, waiting:)
      @events = events
      @enrolled = enrolled
      @waiting = waiting
    end

    def csv
      CsvFile.generate(HEADERS, @events.map { |event| row(event) })
    end

    private

    def row(event)
      limit = event.maximum_participants
      [event.name, event.is_a?(League) ? "League" : "Tournament", *dates(event), event.address.presence,
       @enrolled.fetch(event.id, 0), (limit if limit.finite?), @waiting.fetch(event.id, 0), event.state.to_s,
       event.time_zone]
    end

    # Start and end, both blank while the date is to be announced.
    def dates(event) = event.date_tba ? [nil, nil] : [stamp(event.start_time), stamp(event.end_time)]

    def stamp(time) = time&.strftime("%Y-%m-%d %H:%M")
  end
end
