# frozen_string_literal: true

require "test_helper"

module Events
  # "Add to calendar" (owner, 2026-12-22): the .ics file calendars read (RFC 5545) and the Google Calendar page.
  class CalendarEntryTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 0, organizer: event_organizers(:standard_organizer),
                                       state: :registration_open)
      @event.update!(name: "Coimbra Cup", address: "Rua A 1, Coimbra", start_time: Time.zone.local(2027, 7, 10, 10),
                     end_time: Time.zone.local(2027, 7, 10, 20))
    end

    def entry(event = @event) = CalendarEntry.new(event, url: "https://example.com/t/x")

    # The file's lines, folded ones put back together.
    def lines(event = @event) = entry(event).ics.gsub("\r\n ", "").split("\r\n")

    test "a tournament has its hours in UTC" do
      assert_includes lines, "DTSTART:20270710T090000Z"
      assert_includes lines, "DTEND:20270710T190000Z"
      @event.update!(start_time: Time.zone.local(2027, 1, 9, 10), end_time: Time.zone.local(2027, 1, 9, 20))
      assert_includes lines, "DTSTART:20270109T100000Z"
      assert_includes lines, 'LOCATION:Rua A 1\, Coimbra'
    end

    test "a league is one all-day entry, free, to the day after its last" do
      league = LeagueBuilder.build(players: 0, organizer: event_organizers(:standard_organizer),
                                   start_time: Time.zone.local(2027, 3, 1, 9),
                                   end_time: Time.zone.local(2027, 4, 30, 23))
      file = lines(league)

      assert_includes file, "DTSTART;VALUE=DATE:20270301"
      assert_includes file, "DTEND;VALUE=DATE:20270501"
      assert_includes file, "TRANSP:TRANSPARENT"
      assert_equal 1, file.count("BEGIN:VEVENT")
      assert_match(/09:00.*23:00/, file.find { |line| line.start_with?("DESCRIPTION") })
    end

    test "every line ends in CRLF and has at most 75 octets, no character cut" do
      @event.update!(name: "Campeonato Nacional de Commander da Associação de Coimbrã, edição de março à noite " * 2)
      raw = entry.ics

      assert_equal raw.count("\n"), raw.scan("\r\n").size
      assert(raw.split("\r\n").all? { |line| line.bytesize <= 75 && line.valid_encoding? })
      assert_includes lines, "SUMMARY:#{@event.name.gsub(',', '\,')}"
    end

    test "a text cannot add a line of its own" do
      @event.update_columns(name: "A\\B; C", address: "Rua\r\nATTENDEE:mailto:x@example.com") # rubocop:disable Rails/SkipsModelValidations
      assert_includes lines, 'SUMMARY:A\\\\B\; C'
      assert(lines.none? { |line| line.start_with?("ATTENDEE") })
    end

    test "a changed event is the same entry, newer" do
      before = lines
      travel 1.hour
      @event.update!(start_time: Time.zone.local(2027, 7, 10, 11))
      value = ->(file, name) { file.find { |line| line.start_with?("#{name}:") }.split(":", 2).last }

      assert_equal value.call(before, "UID"), value.call(lines, "UID")
      assert_operator value.call(lines, "SEQUENCE").to_i, :>, value.call(before, "SEQUENCE").to_i
      assert_operator value.call(lines, "DTSTAMP"), :>, value.call(before, "DTSTAMP")
    end

    test "an end before the start leaves the end out" do
      @event.update_columns(end_time: @event.start_time - 1.hour) # rubocop:disable Rails/SkipsModelValidations
      assert(lines.none? { |line| line.start_with?("DTEND") })
      assert_includes entry.google_url, "20270710T090000Z%2F20270710T090000Z"
    end

    test "the Google page gets the name, the dates, the place and the event's page" do
      query = Rack::Utils.parse_query(URI(entry.google_url).query)
      assert_equal ["Coimbra Cup", "20270710T090000Z/20270710T190000Z", "Rua A 1, Coimbra", "https://example.com/t/x"],
                   query.values_at("text", "dates", "location", "details")
    end
  end
end
