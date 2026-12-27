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

  test "the size filter counts the circuit's events" do
    get circuits_path(players: 100)
    assert_not_includes css_select("main").to_s, circuit_path(@circuit)

    get circuits_path
    assert_includes response.body, circuit_path(@circuit)
  end

  test "show lists only the open tournament and counts it alone" do
    get circuit_path(@circuit)

    assert_response :success
    assert_includes response.body, "Open One"
    assert_not_includes response.body, "Draft One"
    assert_select "[data-circuit-season]", text: /0\s*of 1 events played/
    # Owner, 2026-12-24: the event to come is in the banner, the strip and Next events, so About does not repeat it.
    assert_select "[data-circuit-next]", 0
  end

  test "About says when the circuit has no event to come" do
    @circuit.tournaments.destroy_all
    get circuit_path(@circuit)

    assert_select "[data-circuit-points] .card-title", text: "About"
    assert_select "[data-circuit-next]", text: "No upcoming event yet."
  end

  test "the page shows the circuit's points rules, the ties note, one place per player and events played / counted" do
    @circuit.circuit_standings.create!(player: players(:player_one), points: 200, best_result: 100, events_count: 4,
                                       events_counted: 3, tiebreak: [1, 0, 0, 0, 0, 0, 0, 0, 5])
    @circuit.circuit_standings.create!(player: players(:player_two), points: 200, best_result: 100, events_count: 3,
                                       events_counted: 3, tiebreak: [2, 0, 0, 0, 0, 0, 0, 0, 1])

    get circuit_path(@circuit)

    # Owner, 2026-12-27: every tier side by side in one table, no cards that turn by themselves.
    assert_equal ["Players", "Bronze up to 24", "Silver 25 to 39", "Gold 40 or more"], tier_table_row("thead tr")
    rows = (1..3).map { |row| tier_table_row("tbody tr:nth-child(#{row})") }
    assert_equal [["1st", "1000", "1000", "1000"], ["2nd–4th", "50", "100", "200"],
                  ["Rest of the top cut", "20", "40", "80"]], rows
    assert_select "[data-circuit-tiers] th[scope=col] [data-tone=gold]", text: "Gold"
    assert_select "[data-controller~=tier-deck]", 0
    assert_select ".cx-row > .cx-left > [data-circuit-points]", 1
    assert_select ".cx-row > turbo-frame > [data-circuit-standings]", 1, "the info sits beside the standings"
    assert_select "[data-circuit-rules] [data-circuit-ties]", text: /seat 4.*fixed draw/m
    assert_equal(%w[1 2], css_select("[data-circuit-standings] tbody tr td:first-child").map { |cell| cell.text.strip })
    assert_select "[data-circuit-standings] tbody tr:first-child td a.truncate", text: players(:player_two).name
    assert_select "[data-circuit-standings] tbody td", text: "4 (3 count)"
    assert_select "[data-circuit-standings] tbody tr[data-leader]", 1
    assert_select "[data-circuit-standings] tbody tr:first-child [data-standing-gap]", text: "Leader"
    assert_select "[data-circuit-standings] tbody tr:nth-child(2) [data-standing-gap]", text: "−0"
    assert_select "[data-circuit-standings] [data-standings-live]", 0, "no blinking dot (owner, 2026-12-20)"
  end

  test "a circuit with the same points for every event has one column and no sizes" do
    table = Circuits::Rules.default_fixed_tier.merge("first" => 700)
    @circuit.update!(points_rules: Circuits::Rules::DEFAULT.merge("mode" => "fixed", "tiers" => [table]))

    get circuit_path(@circuit)

    assert_equal ["", "Every event"], tier_table_row("thead tr")
    assert_equal %w[1st 700], tier_table_row("tbody tr:nth-child(1)")
  end

  test "the coming events pass under the banner (row on computers, strip on phones) and the season bar counts them" do
    Tournament.create!(name: "Done One", event_organizer: event_organizers(:standard_organizer), circuit: @circuit,
                       state: :finished, start_time: 3.weeks.ago, end_time: 3.weeks.ago)

    get circuit_path(@circuit)

    assert_select "[data-circuit-strip] [data-circuit-coming] [data-coming-event]", 1
    assert_select "[data-circuit-strip] [data-circuit-coming-phone] [data-coming-event]", 1
    assert_select "[data-circuit-coming] [data-coming-event]", text: /Open One/
    assert_select "[data-circuit-season]", text: /1\s*of 2 events played/
    assert_select "[data-circuit-season] .cx-ticks u", 2
    assert_select "[data-circuit-season] .cx-ticks u.on", 1
    assert_select "[data-circuit-next-events] [data-circuit-see-all][for=circuit_all_events]",
                  text: "See all events (2)"
    # Owner, 2026-12-15: the Next events box has See all events at its foot; the button under it said the same.
    assert_select "[data-circuit-all-events-toggle]", 0
  end

  test "a standings row shows the player's profile picture, or the initials without one" do
    users(:player_one).avatar.attach(io: file_fixture("cover1.jpg").open, filename: "a.jpg", content_type: "image/jpeg")
    @circuit.circuit_standings.create!(player: players(:player_one), points: 9, best_result: 9, events_count: 1,
                                       events_counted: 1, tiebreak: [1])
    @circuit.circuit_standings.create!(player: players(:player_two), points: 5, best_result: 5, events_count: 1,
                                       events_counted: 1, tiebreak: [2])

    get circuit_path(@circuit)

    assert_select "[data-circuit-standings] tbody tr:nth-child(1) img[data-standings-avatar]", 1
    assert_select "[data-circuit-standings] tbody tr:nth-child(2) img[data-standings-avatar]", 0
    assert_select "[data-circuit-standings] tbody tr:nth-child(2) [data-standings-initials]",
                  text: players(:player_two).name.split.first(2).pluck(0).join.upcase
  end

  test "the info box has the description and the organizer, and the next events box lists the open events" do
    @circuit.update!(description: "A season of stages.")

    get circuit_path(@circuit)

    assert_select "[data-circuit-points] .card-title", text: "About"
    assert_select "[data-circuit-points] [data-circuit-description]", text: "A season of stages."
    assert_select "[data-circuit-points] [data-circuit-organizer]", text: /Organized by/
    assert_select "[data-circuit-points] .cx-sub", text: "What counts"
    assert_select "[data-circuit-strip] [data-circuit-tiers] .cx-cap", text: "How points are given"
    assert_select "[data-circuit-next-events] a[data-next-event]", 1
    # One event keeps one row; the rest of the box says there are no more (owner, 2026-12-07).
    assert_select "[data-circuit-next-events] [data-no-more-events]", text: "No more events"
    assert_select "[data-circuit-next-events] a[data-next-event=open-one][href=?]", play_event_path("open-one")
  end

  test "a circuit without a banner gets the automatic one on its card and on its page" do
    get circuits_path
    card = "a[data-circuit='#{@circuit.id}']"
    assert_select "#{card} .cc-cov [data-auto-banner]", 1
    assert_select "#{card} .cc-cov [data-auto-banner] .lp-evr-flaps", 0, "only the picture: the name is under it"

    get circuit_path(@circuit)
    assert_select "[data-circuit-hero] [data-auto-banner]", 1
    assert_select "[data-circuit-hero] [data-auto-banner] .lp-evr-flaps", 0, "the page has the name in its own box"

    @circuit.banner.attach(io: file_fixture("cover1.jpg").open, filename: "b.jpg", content_type: "image/jpeg")
    get circuits_path
    assert_select "a[data-circuit='#{@circuit.id}'] [data-auto-banner]", 0
    get circuit_path(@circuit)
    assert_select "[data-circuit-hero] [data-auto-banner]", 0
  end

  test "an event finished before its dates is listed under Past, not Upcoming" do
    Tournament.create!(name: "Early End", event_organizer: event_organizers(:standard_organizer), circuit: @circuit,
                       state: :finished, start_time: 1.week.from_now, end_time: 1.week.from_now + 8.hours)

    get circuit_path(@circuit)
    assert_select "[data-ticket-grid] [data-upcoming-event='early-end']", 0
    assert_select "[data-circuit-coming] a[href=?]", play_event_path("open-one"), 1
    assert_select "[data-circuit-register]", 0

    get circuit_path(@circuit, filter: "past")
    assert_select "[data-ticket-grid] [data-upcoming-event='early-end']"
  end

  test "the Upcoming / Past switch swaps the events in place; tickets still open as full pages" do
    get circuit_path(@circuit)

    assert_select "turbo-frame#circuit_events[target=_top] [data-circuit-events-switch]" do
      # Upcoming · Past, then Grid · List.
      assert_select "a[data-turbo-frame=circuit_events]", 4
      assert_select "[data-view-switch] a.seg-on", text: "Grid"
    end
    assert_select "turbo-frame#circuit_events [data-ticket-grid]"
    # Show all swaps the standings alone, so the events keep their filter.
    assert_select "turbo-frame#circuit_standings[target=_top] [data-circuit-standings]"
  end

  test "computers: the events stay folded behind See all events until a list is asked for; List shows rows" do
    get circuit_path(@circuit)
    assert_select "[data-circuit-all-events] input#circuit_all_events:not([checked])"
    assert_select "label[for=circuit_all_events]", text: /\ASee all events \(\d+\)\z/

    get circuit_path(@circuit, view: "list")
    assert_select "[data-circuit-all-events] input#circuit_all_events[checked]"
    # The list is for computers; phones keep the tickets.
    assert_select "[data-circuit-all-events] .max-md\\:hidden [data-event-list]"
    assert_select "[data-circuit-all-events] .md\\:hidden [data-ticket-grid]"
    assert_equal "list", cookies[:events_view]
  end

  test "standings stop at 20 with Show all; events switch between upcoming and past" do
    organizer = event_organizers(:standard_organizer)
    Tournament.create!(name: "Past One", event_organizer: organizer, circuit: @circuit, state: :finished,
                       start_time: 3.weeks.ago, end_time: 3.weeks.ago + 8.hours)
    24.times do |i|
      player = Player.create!(key: "circuit-#{i}-#{SecureRandom.hex(3)}", guest_name: "Grinder #{i}")
      @circuit.circuit_standings.create!(player: player, points: 100 - i, events_count: 1)
    end

    get circuit_path(@circuit)
    assert_select "[data-circuit-standings] tbody tr", 20
    assert_select "[data-circuit-standings] a[data-show-all][href=?]", circuit_path(@circuit, all: 1),
                  text: "Show all 24"
    assert_select "[data-ticket-grid] [data-upcoming-event='open-one'] [data-ticket-tier][data-tone=bronze]",
                  text: "Bronze"
    assert_select "[data-ticket-grid] [data-upcoming-event='past-one']", 0

    get circuit_path(@circuit, all: 1, filter: "past")
    assert_select "[data-circuit-standings] tbody tr", 24
    assert_select "[data-circuit-standings] a[data-show-top][data-turbo-frame=circuit_standings]"
    assert_select "[data-circuit-events-switch] a.seg-on", text: "Past"
    assert_select "[data-ticket-grid] [data-upcoming-event='past-one']"
    assert_select "[data-ticket-grid] [data-upcoming-event='open-one']", 0
    # The banner still names the next event (no Register button: the tickets below have it).
    assert_select "[data-circuit-coming] a[href=?]", play_event_path("open-one"), 1
    assert_select "[data-circuit-season]", text: /1\s*of 2 events played/
  end

  test "index counts only the open tournament" do
    get circuits_path

    assert_response :success
    assert_select "[data-circuit=?] [data-circuit-events]", @circuit.id, text: /\A\s*1\s*Event\s*\z/
  end

  test "an index card shows the events, the different players entered and the season" do
    [players(:player_one), players(:player_two)].each do |player|
      @open.event_participants.create!(player: player, accepted_terms: true)
    end
    @open.event_participants.create!(player: players(:player_three), accepted_terms: true, waitlisted: true,
                                     waitlist_position: 1)
    @draft.event_participants.create!(player: players(:player_four), accepted_terms: true)
    second = Tournament.create!(name: "Open Two", event_organizer: @circuit.event_organizer, circuit: @circuit,
                                state: :registration_open, start_time: 1.week.from_now, end_time: 2.weeks.from_now)
    second.event_participants.create!(player: players(:player_one), accepted_terms: true)

    get circuits_path

    card = "[data-circuit='#{@circuit.id}']"
    assert_select "#{card} [data-circuit-events] b", text: "2"
    assert_select "#{card} [data-card-players] b", text: "2",
                                                   message: "one person twice, waiting list and drafts left out"
    assert_select "#{card} [data-card-players] span", text: "Players"
    assert_select "#{card} [data-card-season] b", text: 1.week.from_now.year.to_s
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

  # A row of the points table, cell by cell.
  def tier_table_row(row)
    css_select("[data-circuit-tiers] #{row}").first.css("th, td").map { |cell| cell.text.squish }
  end

  def circuit_ids_in_page = css_select("[data-circuit]").pluck("data-circuit")

  # These circuits come in this order on the page (other listed circuits ignored).
  def assert_order(*circuits)
    assert_equal circuits.map(&:id), circuit_ids_in_page & circuits.map(&:id)
  end
  # Owner on the real site, 2026-12-11: the organizer's logo was missing inside the circuit (initials only).
  test "the organizer line shows the organizer's logo, or their initials without one" do
    get circuit_path(@circuit)
    assert_select "[data-circuit-organizer] img", 0
    assert_select "[data-circuit-organizer] i"

    @circuit.event_organizer.logo.attach(io: file_fixture("cover1.jpg").open, filename: "logo.jpg",
                                         content_type: "image/jpeg")
    get circuit_path(@circuit)

    assert_select "[data-circuit-organizer] img[data-organizer-logo][alt='']"
    assert_select "[data-circuit-organizer] i", 0
  end
end
