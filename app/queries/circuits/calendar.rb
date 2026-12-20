# frozen_string_literal: true

module Circuits
  # The circuit page's calendar (owner, 2026-12-20), from the events the page already lists: the next two dates for
  # the banner and the months of the Calendar view in Next events. Reads no database.
  class Calendar
    NEXT_DATES = 2

    def initialize(events, today: Date.current)
      @events = events
      @today = today
    end

    # The next events still to come (not finished, end not passed, a real date), soonest first.
    def next_dates = coming.first(NEXT_DATES)

    # The first day of every month from the earlier of the first dated event and today to the later of the last one
    # and today.
    def months
      days = by_day.keys + [@today]
      month = days.min.beginning_of_month
      last = days.max.beginning_of_month
      list = []
      while month <= last
        list << month
        month = month.next_month
      end
      list
    end

    def opening_month = (coming.first&.start_time&.to_date || @today).beginning_of_month

    def events_on(day) = by_day.fetch(day, [])

    def played?(event) = event.finished? || event.end_time < Time.current

    private

    def dated = @dated ||= @events.select { |event| event.start_time && event.end_time && !event.date_tba }

    def coming = @coming ||= dated.reject { |event| played?(event) }.sort_by(&:start_time)

    def by_day = @by_day ||= dated.sort_by(&:start_time).group_by { |event| event.start_time.to_date }
  end
end
