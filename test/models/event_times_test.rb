# frozen_string_literal: true

require "test_helper"

# Each event is in its own place's hours (owner, 2026-12-22): typed and shown in its time zone.
class EventTimesTest < ActiveSupport::TestCase
  SAO_PAULO = "America/Sao_Paulo"

  setup do
    @event = TournamentBuilder.build(players: 0, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
  end

  test "an event given no zone is on the site's" do
    @event.update!(start_time: "2027-07-10T10:00", end_time: "2027-07-10T20:00")
    assert_equal "Europe/Lisbon", @event.time_zone
    assert_predicate @event, :site_zone?
    assert_equal Time.utc(2027, 7, 10, 9), @event.reload.start_time
  end

  test "typed hours are read in the event's zone, whatever the order and the way they are given" do
    ten = { start_time: "2027-01-10T10:00", time_zone: SAO_PAULO }
    assigned = Tournament.new
    assigned.attributes = ten.stringify_keys
    [Tournament.new(ten), Tournament.new(ten.stringify_keys), assigned, League.new(ten)].each do |event|
      assert_equal Time.utc(2027, 1, 10, 13), event.start_time
      assert_equal 10, event.start_time.hour
    end
  end

  test "the zone changed alone keeps the moment, and the same text again changes nothing" do
    @event.update!(start_time: Time.zone.local(2027, 7, 10, 10), end_time: Time.zone.local(2027, 7, 10, 20))
    moment = @event.start_time.utc
    @event.update!(time_zone: "Europe/Madrid")
    assert_equal moment, @event.reload.start_time.utc
    assert_equal 11, @event.start_time.hour

    @event.assign_attributes(start_time: @event.start_time.strftime("%Y-%m-%dT%H:%M:%S"))
    assert_not @event.changed?
  end

  test "a text that is no date is blank" do
    %w[rubbish 2027-13-01T10:00].each do |text|
      @event.start_time = text
      assert_nil @event.start_time
      assert_not @event.valid?
    end
  end

  test "an unknown zone is refused; one dropped from the list later still reads and saves" do
    assert_not @event.update(time_zone: "Mars/Base")
    @event.reload.update_columns(time_zone: "Mars/Base") # rubocop:disable Rails/SkipsModelValidations
    assert_equal "Lisbon", @event.reload.start_time.time_zone.name
    assert_predicate @event, :valid?
  end

  test "registration opens at the event's hour" do
    @event.update!(time_zone: SAO_PAULO, start_time: "2027-01-20T10:00", end_time: "2027-01-20T20:00",
                   registration_opens_at: "2027-01-10T18:00")
    travel_to(Time.utc(2027, 1, 10, 20, 59)) { assert_predicate @event, :registration_waiting? }
    travel_to(Time.utc(2027, 1, 10, 21, 0, 1)) { assert_not @event.registration_waiting? }
  end

  # The newer list files (zone1970.tab, which TZInfo prefers) give the Netherlands Brussels and Sweden Berlin.
  test "the cities are each country's own, whichever list files the server has" do
    { "NL" => "Europe/Amsterdam", "SE" => "Europe/Stockholm", "HR" => "Europe/Zagreb", "IS" => "Atlantic/Reykjavik",
      "CD" => "Africa/Kinshasa" }.each { |code, zone| assert_equal zone, EventZone.main(code) }
  end

  test "the database knows every zone of the list" do
    known = Event.connection.select_values("SELECT name FROM pg_timezone_names")
    assert_empty EventZone.all - known
  end

  test "each country starts on its main zone, and every one is in the list" do
    { "PT" => "Europe/Lisbon", "ES" => "Europe/Madrid", "BR" => SAO_PAULO, "US" => "America/New_York",
      nil => "Europe/Lisbon", "XK" => "Europe/Lisbon" }.each { |code, zone| assert_equal zone, EventZone.main(code) }
    assert_empty Event.country_codes.map { |code| EventZone.main(code) } - EventZone.all
  end
end
