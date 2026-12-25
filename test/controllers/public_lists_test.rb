# frozen_string_literal: true

require "test_helper"

# The public lists (/events, /tournaments, /leagues, /circuits) on the M7 design: event tickets, the Upcoming · Past
# switch, the league page and the circuit standings card.
class PublicListsTest < ActionDispatch::IntegrationTest
  test "events lists tournaments and leagues as tickets, a tournament to /t/:slug and a league to /leagues/:id" do
    get events_path

    assert_response :success
    tournament = events(:medium_tournament)
    league = leagues(:standard_league)
    page = play_event_path(tournament.slug)
    # The C1 ticket (2026-12-13): the whole ticket is a link to the event, with no View event or Register.
    assert_select "[data-upcoming-event=?] a[data-ticket-hit][href=?]", tournament.slug, page
    assert_select "[data-upcoming-event=?] a[data-ticket-hit][href=?]", league.slug, league_path(league.slug)
    assert_select "[data-upcoming-event] a[data-register]", count: 0
    assert_select "[data-list-filter] a.seg-on", text: "Upcoming"
    # The banner: title, the switch inside it and the mosaic of the 48 commander arts, each one once.
    assert_select "header.evb[data-list-header] h1", text: "Events"
    assert_select "header.evb [data-list-filter]"
    srcs = css_select("header.evb .evb-art img").pluck("src")
    assert_equal 48, srcs.size
    assert_equal srcs.uniq, srcs, "no art twice in the banner"
    assert_select "header.evb .evb-eye", 0
  end

  # A browser would ask for the resized variant, which needs libvips (not on CI); the markup is checked here.
  test "events show each cover blurred behind its ticket" do
    tournament = events(:medium_tournament)
    league = leagues(:standard_league)
    [[tournament, "cover1.jpg"], [league, "cover2.jpg"]].each do |event, file|
      event.cover.attach(io: Rails.root.join("test/fixtures/files", file).open, filename: file,
                         content_type: "image/jpeg")
    end

    get events_path

    [tournament, league].each do |event|
      assert_select "[data-upcoming-event=?] .lp-evr-ban[style*='/rails/active_storage/representations/']", event.slug
    end
  end

  test "an event of the viewer's running now is listed once, under running now" do
    swiss = events(:small_tournament_swiss) # swiss, starts next week, player_one is enrolled (fixtures)
    post session_path, params: { session: { email_address: users(:player_one).email_address, password: "password123" } }

    get events_path

    assert_select "[data-upcoming-event=?]", swiss.slug, count: 1
    assert_select "[data-ticket-grid]:first-of-type h2", text: "Your events running now"
    assert_select "[data-ticket-grid]:first-of-type [data-upcoming-event=?]", swiss.slug
  end

  test "past events show finished tournaments and mark Past" do
    get events_path(filter: "past")

    assert_response :success
    assert_select "[data-upcoming-event=?]", events(:finished_tournament).slug
    assert_select "[data-upcoming-event=?]", events(:medium_tournament).slug, count: 0
    assert_select "[data-list-filter] a.seg-on", text: "Past"
  end

  test "tournaments and leagues indexes render tickets in Portuguese" do
    get tournaments_path(locale: "pt")
    assert_select "h1", text: "Torneios"
    assert_select "[data-upcoming-event=?]", events(:medium_tournament).slug

    get leagues_path(locale: "pt")
    assert_select "h1", text: "Ligas"
    assert_select "[data-upcoming-event=?]", leagues(:standard_league).slug
  end

  test "the league page has the event header and the About card" do
    league = leagues(:standard_league)

    get league_path(league)

    assert_response :success
    assert_select "[data-event-header] h1", text: league.name
    assert_select "[data-about] .card-title", text: "About"
  end

  test "a circuit's standings show rank, player, points and events, best first" do
    circuit = circuits(:standard_circuit)
    circuit.circuit_standings.create!(player: players(:player_one), points: 5, events_count: 1)
    circuit.circuit_standings.create!(player: players(:player_two), points: 12, events_count: 2)

    get circuit_path(circuit)

    assert_response :success
    assert_select "[data-circuit-standings] tbody tr", 2
    assert_select "[data-circuit-standings] tbody tr:first-child td", text: "12"
    assert_select "[data-circuit-standings] tbody tr:first-child td a", text: players(:player_two).name
  end
  test "the events list ends with the full site footer of the landing" do
    get events_path

    assert_select "footer[data-site-footer]", 1
  end

  # Every page ends with the full site footer (issue #262), not a short line of its own; Organizer mode too since
  # 2026-12-05 (owner: it had no footer).
  test "the profile, the account page, the lists and Organizer mode end with the full site footer" do
    post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                            password: "password123" } }

    [profile_path(users(:player_one).handle), account_path, circuits_path, my_events_path].each do |page|
      get page

      assert_response :success, page
      assert_select "footer[data-site-footer]", 1, page
      assert_select "footer", 1, page
    end

    get organizer_root_path
    assert_select "footer[data-site-footer]", 1
    assert_select "footer", 1
  end

  test "circuits open with the same short banner as events and my events, without the Upcoming and Past switch" do
    get circuits_path

    assert_response :success
    assert_select "header.evb[data-list-header] h1", text: "Circuits"
    assert_select "header.evb .evb-lead", 0 # only the title (owner, 2026-12-25)
    assert_select "header.evb [data-list-filter]", 0
  end
end
