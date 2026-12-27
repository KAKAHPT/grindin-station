# frozen_string_literal: true

require "test_helper"

# Unlisted events (owner, 2026-12-17, "Contam"): kept out of every list (Events, the organizer's page,
# circuits, the Road, search engines, the feed); anyone with the link sees the event and registers; its results count.
class UnlistedEventsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per list
  setup do
    @organizer = event_organizers(:standard_organizer)
    @hidden = event("Hidden Cup Zeta", unlisted: true)
    @shown = event("Shown Cup Zeta")
  end

  teardown { Features.settings = nil }

  test "the event lists leave it out" do
    [events_path, events_path(view: "list"), upcoming_events_path, tournaments_path,
     organizer_profile_path(@organizer.user.handle)].each do |path|
      get path
      assert_response :success
      assert_includes response.body, @shown.name, path
      assert_not_includes response.body, @hidden.name, path
    end
  end

  test "the organizer's page and the organizers list count only the listed events" do
    listed = Event.where(event_organizer: @organizer, unlisted: false).where.not(state: [0, 6]).count

    get organizer_profile_path(@organizer.user.handle)
    assert_select "[data-organizer-stats] [data-stat=events]", text: "#{listed} events"

    get organizers_path
    assert_select "[data-organizer-events]", text: "#{listed} events"
  end

  test "the filters do not offer its country" do
    @hidden.update!(country: "IS")
    get events_path

    assert_select "option[value=IS]", 0
  end

  test "the sitemap and the organizer's events feed leave it out" do
    get sitemap_path
    assert_includes response.body, @shown.slug
    assert_not_includes response.body, @hidden.slug

    get api_v1_organizer_events_path(@organizer.user.handle)
    assert_response :success
    names = response.parsed_body.to_s
    assert_includes names, @shown.name
    assert_not_includes names, @hidden.name
  end

  test "a circuit's page and card leave it out" do
    circuit = circuits(:standard_circuit)
    [@hidden, @shown].each { |event| event.update!(circuit: circuit) }

    get circuit_path(circuit)
    assert_includes response.body, @shown.name
    assert_not_includes response.body, @hidden.name
  end

  test "the Road to Euro page leaves out an unlisted qualifier" do
    [@hidden, @shown].each { |event| event.update_columns(road_ticket_count: 2, country: "PT") } # rubocop:disable Rails/SkipsModelValidations

    get road_path
    assert_includes response.body, @shown.name
    assert_not_includes response.body, @hidden.name
  end

  test "anyone with the link sees it, search engines are told not to list it, and players register" do
    get play_event_path(@hidden.slug)
    assert_response :success
    assert_select "meta[name=robots][content=noindex]", 1
    assert_select "script[type='application/ld+json']", 0

    get play_event_path(@shown.slug)
    assert_select "meta[name=robots]", 0
    assert_select "script[type='application/ld+json']", 1

    post session_path, params: { session: { email_address: users(:player_one).email_address, password: "password123" } }
    assert_difference -> { @hidden.event_participants.count }, 1 do
      post tournament_event_participants_path(@hidden), params: { event_participant: { accepted_terms: "1" } }
    end
  end

  test "an unlisted league's page is not listed by search engines either" do
    league = LeagueBuilder.build(players: 0, organizer: @organizer, state: :registration_open)
    league.update!(unlisted: true)

    get league_path(league)
    assert_response :success
    assert_select "meta[name=robots][content=noindex]", 1
  end

  test "it gets no automatic result post and cannot be posted about on the feed" do
    finished = TournamentBuilder.build(players: 4, organizer: @organizer, state: :finished)
    finished.update!(unlisted: true)
    finished.event_participants.order(:id).first.update_column(:final_position, 1) # rubocop:disable Rails/SkipsModelValidations

    Tournaments::FinishTournamentJob.new.send(:post_result, finished)
    assert_not Post.exists?(event: finished)
    assert_not_includes Post.postable_events_for(users(:organizer_user)), finished
  end

  test "the player still finds it among their own events" do
    player = players(:player_one)
    EventParticipant.create!(event: @hidden, player: player, accepted_terms: true)
    post session_path, params: { session: { email_address: users(:player_one).email_address, password: "password123" } }

    get my_events_path
    assert_includes response.body, @hidden.name
  end

  test "the organizer marks a tournament unlisted on its settings" do
    post session_path, params: { session: { email_address: "organizer@example.com", password: "password123" } }
    tournament = events(:medium_tournament)
    get edit_organizer_tournament_path(tournament)
    assert_select "input[type=checkbox][name='tournament[unlisted]']"

    patch organizer_tournament_path(tournament), params: { tournament: { unlisted: "1" } }
    assert_predicate tournament.reload, :unlisted?
  end

  test "the organizer marks a league unlisted on its form" do
    post session_path, params: { session: { email_address: "organizer@example.com", password: "password123" } }
    league = leagues(:standard_league)
    get edit_organizer_league_path(league)
    assert_select "input[type=checkbox][name='league[unlisted]']"

    patch organizer_league_path(league), params: { league: { unlisted: "1" } }
    assert_predicate league.reload, :unlisted?
  end

  test "the organizer's banners say when registration opens and that the event is unlisted" do
    opens = Time.zone.parse("2030-03-20 18:00")
    tournament = events(:medium_tournament)
    tournament.update!(unlisted: true, registration_opens_at: opens,
                       start_time: opens + 1.day, end_time: opens + 2.days)
    league = LeagueBuilder.build(players: 0, organizer: @organizer, state: :registration_open)
    league.update!(unlisted: true)

    travel_to(opens - 1.day) do
      post session_path, params: { session: { email_address: "organizer@example.com", password: "password123" } }
      get organizer_tournament_path(tournament)
      assert_select "[data-desk-opens]", text: "Registration opens on 20 Mar at 18:00."
      assert_select "[data-desk-unlisted]", text: "Unlisted"

      get organizer_league_path(league)
      assert_select "[data-desk-opens]", 0
      assert_select "[data-desk-unlisted]", text: "Unlisted"
    end

    post session_path, params: { session: { email_address: "organizer@example.com", password: "password123" } }
    get organizer_tournament_path(@shown)
    assert_response :success
    assert_select "[data-desk-unlisted]", 0
  end

  private

  def event(name, unlisted: false)
    Tournament.create!(name: name, event_organizer: @organizer, state: :registration_open, unlisted: unlisted,
                       start_time: 3.days.from_now, end_time: 3.days.from_now + 8.hours)
  end
end
