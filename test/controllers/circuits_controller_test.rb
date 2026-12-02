# frozen_string_literal: true

require "test_helper"

# A visitor sees a circuit's open events only: drafts and canceled events stay out of the lists and the counts.
class CircuitsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @circuit = circuits(:standard_circuit)
    organizer = event_organizers(:standard_organizer)
    @open = Tournament.create!(name: "Open One", event_organizer: organizer, circuit: @circuit,
                               state: :registration_open, start_time: 1.week.from_now, end_time: 2.weeks.from_now)
    @draft = Tournament.create!(name: "Draft One", event_organizer: organizer, circuit: @circuit,
                                state: :draft, start_time: 1.week.from_now, end_time: 2.weeks.from_now)
  end

  test "show lists only the open tournament and counts it alone" do
    get circuit_path(@circuit)

    assert_response :success
    assert_includes response.body, "Open One"
    assert_not_includes response.body, "Draft One"
    assert_select "[data-circuit-events]", text: /\b1 event\b/
  end

  test "the page shows the circuit's points rules, the ties note, one place per player and events played / counted" do
    @circuit.circuit_standings.create!(player: players(:player_one), points: 200, best_result: 100, events_count: 4,
                                       events_counted: 3, tiebreak: [1, 0, 0, 0, 0, 0, 0, 0, 5])
    @circuit.circuit_standings.create!(player: players(:player_two), points: 200, best_result: 100, events_count: 3,
                                       events_counted: 3, tiebreak: [2, 0, 0, 0, 0, 0, 0, 0, 1])

    get circuit_path(@circuit)

    assert_select "[data-circuit-rules] [data-circuit-tier-card]", 3
    assert_select "[data-circuit-rules] [data-circuit-tier-card][data-tone=gold]", text: /40 or more players/
    assert_equal(["1st1000 pts", "2nd–4th200 pts", "Rest of the top cut80 pts"],
                 css_select("[data-circuit-tier-card][data-tone=gold] dl div").map { |row| row.text.squish })
    assert_select "[data-circuit-points] + turbo-frame > [data-circuit-standings]", 1, "points come before standings"
    assert_select "[data-circuit-rules] [data-circuit-ties]", text: /seat 4.*fixed draw/m
    assert_equal(%w[1 2], css_select("[data-circuit-standings] tbody tr td:first-child").map { |cell| cell.text.strip })
    assert_select "[data-circuit-standings] tbody tr:first-child td", text: players(:player_two).name
    assert_select "[data-circuit-standings] tbody td", text: "4 (3 count)"
  end

  test "an event finished before its dates is listed under Past, not Upcoming" do
    Tournament.create!(name: "Early End", event_organizer: event_organizers(:standard_organizer), circuit: @circuit,
                       state: :finished, start_time: 1.week.from_now, end_time: 1.week.from_now + 8.hours)

    get circuit_path(@circuit)
    assert_select "[data-ticket-grid] [data-upcoming-event='early-end']", 0
    assert_select "[data-circuit-next] a[href=?]", play_event_path("open-one")
    assert_select "[data-circuit-register]", 0

    get circuit_path(@circuit, filter: "past")
    assert_select "[data-ticket-grid] [data-upcoming-event='early-end']"
  end

  test "the Upcoming / Past switch swaps the events in place; tickets still open as full pages" do
    get circuit_path(@circuit)

    assert_select "turbo-frame#circuit_events[target=_top] [data-circuit-events-switch]" do
      assert_select "a[data-turbo-frame=circuit_events]", 2
    end
    assert_select "turbo-frame#circuit_events [data-ticket-grid]"
    # Show all swaps the standings alone, so the events keep their filter.
    assert_select "turbo-frame#circuit_standings[target=_top] [data-circuit-standings]"
  end

  test "standings stop at 16 with Show all; events switch between upcoming and past" do
    organizer = event_organizers(:standard_organizer)
    Tournament.create!(name: "Past One", event_organizer: organizer, circuit: @circuit, state: :finished,
                       start_time: 3.weeks.ago, end_time: 3.weeks.ago + 8.hours)
    20.times do |i|
      player = Player.create!(key: "circuit-#{i}-#{SecureRandom.hex(3)}", guest_name: "Grinder #{i}")
      @circuit.circuit_standings.create!(player: player, points: 100 - i, events_count: 1)
    end

    get circuit_path(@circuit)
    assert_select "[data-circuit-standings] tbody tr", 16
    assert_select "[data-circuit-standings] a[data-show-all][href=?]", circuit_path(@circuit, all: 1),
                  text: "Show all 20"
    assert_select "[data-circuit-players]", text: "20 players ranked"
    assert_select "[data-ticket-grid] [data-upcoming-event='open-one'] [data-ticket-tier][data-tone=bronze]",
                  text: "Bronze"
    assert_select "[data-ticket-grid] [data-upcoming-event='past-one']", 0

    get circuit_path(@circuit, all: 1, filter: "past")
    assert_select "[data-circuit-standings] tbody tr", 20
    assert_select "[data-circuit-standings] a[data-show-top][data-turbo-frame=circuit_standings]"
    assert_select "[data-circuit-events-switch] a.seg-on", text: "Past"
    assert_select "[data-ticket-grid] [data-upcoming-event='past-one']"
    assert_select "[data-ticket-grid] [data-upcoming-event='open-one']", 0
    # The hero still names the next event (no Register button: the tickets below have it).
    assert_select "[data-circuit-next] a[href=?]", play_event_path("open-one")
    assert_select "[data-circuit-events]", text: /\b2 events\b/
  end

  test "index counts only the open tournament" do
    get circuits_path

    assert_response :success
    assert_select "[data-circuit=?] [data-circuit-events]", @circuit.id, text: /\b1 event\b/
  end
  test "index sorts featured first by default, by name or by organizer on request" do
    other_user = User.create!(name: "Aveiro Org", handle: "aveiro-org", password: "password123",
                              email_address: "aveiro-#{SecureRandom.hex(3)}@example.com")
    other = EventOrganizer.create!(user: other_user)
    zed = Circuit.create!(name: "Zed Circuit", event_organizer: other, featured: true)
    alpha = Circuit.create!(name: "Alpha Circuit", event_organizer: event_organizers(:standard_organizer))

    get circuits_path
    assert_order zed, alpha, @circuit
    assert_select "select[name=sort] option[selected][value=featured]"

    get circuits_path(sort: "name")
    assert_order alpha, @circuit, zed

    get circuits_path(sort: "organizer")
    assert_order zed, alpha, @circuit
  end

  test "index filters by circuit name, organizer, and season / country / format through the circuit's events" do
    other_user = User.create!(name: "Aveiro Org", handle: "aveiro-org", password: "password123",
                              email_address: "aveiro-#{SecureRandom.hex(3)}@example.com")
    other = Circuit.create!(name: "Legacy League", event_organizer: EventOrganizer.create!(user: other_user))
    Tournament.create!(name: "Legacy Open", event_organizer: other.event_organizer, circuit: other, country: "ES",
                       format: "one_v_one", game_format: "legacy", state: :registration_open,
                       start_time: Time.zone.local(2025, 3, 1, 10), end_time: Time.zone.local(2025, 3, 1, 20))

    get circuits_path(q: "legacy")
    assert_order other
    assert_select "[data-circuit=?]", @circuit.id, count: 0
    assert_select "[data-chip]", text: /Legacy|legacy/

    get circuits_path(organizer: "aveiro-org")
    assert_select "[data-circuit=?]", @circuit.id, count: 0
    assert_select "[data-circuit=?]", other.id

    get circuits_path(play: "legacy")
    assert_select "[data-circuit=?]", @circuit.id, count: 0
    assert_select "[data-circuit=?]", other.id

    get circuits_path(season: 2025, country: "ES")
    assert_select "[data-circuit=?]", @circuit.id, count: 0
    assert_select "[data-circuit=?]", other.id
    assert_select "[data-clear-all]"

    get circuits_path(q: "nothing like this")
    assert_select "[data-list-empty]"
  end

  private

  def circuit_ids_in_page = css_select("[data-circuit]").pluck("data-circuit")

  # These circuits come in this order on the page (other listed circuits ignored).
  def assert_order(*circuits)
    assert_equal circuits.map(&:id), circuit_ids_in_page & circuits.map(&:id)
  end
end
