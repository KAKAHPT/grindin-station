# frozen_string_literal: true

module Events
  # An event as one calendar entry: the .ics file (RFC 5545) and the prefilled Google Calendar page. A tournament has
  # its hours, in UTC; a league, open for weeks, is one all-day entry from its first to its last day, marked free so
  # it does not block the player's calendar.
  class CalendarEntry
    GOOGLE = "https://calendar.google.com/calendar/render"
    UTC = "%Y%m%dT%H%M%SZ"
    DAY = "%Y%m%d"

    # url: the event's public page. zone_note: " (local time, Madrid)" after the hours written as text, or nil.
    def initialize(event, url:, zone_note: nil)
      @event = event
      @url = url
      @zone_note = zone_note
    end

    def ics
      ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Grindin Station//Events//EN", "BEGIN:VEVENT", *identity, *times,
       *texts, "END:VEVENT", "END:VCALENDAR"].compact.map { |line| "#{fold(line)}\r\n" }.join
    end

    def google_url
      query = { action: "TEMPLATE", text: @event.name, dates: google_dates, details: details, location: place }
      "#{GOOGLE}?#{query.compact.to_query}"
    end

    private

    # The same UID for good, so a second tap is the same entry. With no METHOD, DTSTAMP is the last change (RFC 5545
    # 3.8.7.2). SEQUENCE grows with every change: the seconds from creation to the last one.
    def identity
      ["UID:#{@event.id}", "DTSTAMP:#{utc(@event.updated_at)}",
       "SEQUENCE:#{[(@event.updated_at - @event.created_at).to_i, 0].max}"]
    end

    def times
      return ["DTSTART;VALUE=DATE:#{day(first_day)}", "DTEND;VALUE=DATE:#{day(after_last_day)}"] if all_day?

      ["DTSTART:#{utc(@event.start_time)}", ("DTEND:#{utc(finish)}" if finish > @event.start_time)]
    end

    def texts
      ["SUMMARY:#{escape(@event.name)}", ("LOCATION:#{escape(place)}" if place), "DESCRIPTION:#{escape(details)}",
       "URL:#{@url}", "STATUS:#{@event.canceled? ? 'CANCELLED' : 'CONFIRMED'}",
       "TRANSP:#{all_day? ? 'TRANSPARENT' : 'OPAQUE'}"]
    end

    def google_dates
      return "#{day(first_day)}/#{day(after_last_day)}" if all_day?

      "#{utc(@event.start_time)}/#{utc(finish)}"
    end

    # A league's own hours are lost in an all-day entry, so its text carries them.
    def details
      return @url unless all_day?

      format = I18n.t("play.events.time_format")
      "#{I18n.l(@event.start_time, format: format)} – #{I18n.l(finish, format: format)}#{@zone_note}\n#{@url}"
    end

    def place = @event.online? ? I18n.t("leagues.online.place") : @event.address.to_s.squish.presence

    def all_day? = @event.is_a?(League)

    # Nothing stops an organizer from saving an end before the start.
    def finish = [@event.end_time, @event.start_time].max

    def first_day = @event.start_time.to_date

    # An all-day DTEND is the day after the last one.
    def after_last_day = finish.to_date + 1

    def utc(time) = time.utc.strftime(UTC)

    def day(date) = date.strftime(DAY)

    def escape(text)
      text.gsub(/\r\n?/, "\n").gsub(/[\\;,]/) { |char| "\\#{char}" }.gsub("\n", "\\n").gsub(/[[:cntrl:]]/, "")
    end

    # At most 75 octets a line, never in the middle of a character; the next line starts with a space.
    def fold(line)
      width = 0
      line.each_char.with_object(+"") do |char, folded|
        if width + char.bytesize > 75
          folded << "\r\n "
          width = 1
        end
        folded << char
        width += char.bytesize
      end
    end
  end
end
