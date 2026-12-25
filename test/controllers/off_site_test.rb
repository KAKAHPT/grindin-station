# frozen_string_literal: true

require "test_helper"

# Admin → Events and Admin → Organizers, On the site (owner, 2026-12-25): somebody tries the software on the real site
# and nobody else sees it nor has a figure changed by it. Each test takes the event off by both ways: the event's own
# button and its organizer's.
class OffSiteTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per place
  include MetagameWorld

  KINNAN = "Kinnan, Bonder Prodigy"

  setup do
    clear_finished_tournaments
    @tester =
      users(:player_two).then do |user|
        user.event_organizer || EventOrganizer.create!(user: user, name: "Loja Teste")
      end
    @tester.user.update_columns(handle: "loja-teste", confirmed_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    @real = coming("Real Cup", event_organizers(:standard_organizer))
    @trial = coming("Trial Cup", @tester)
    @played = finished_tournament(at: 5.days.ago, country: "PT", name: "Played Trial",
                                  commanders: [KINNAN] + ([nil] * 7))
    @played.update_columns(event_organizer_id: @tester.id) # rubocop:disable Rails/SkipsModelValidations
    @winner = @played.event_participants.find_by!(final_position: 1).player
  end

  test "the lists, the search engines and the feed of an organizer's events" do
    paths = { events_path => @trial, events_path(view: "list") => @trial, events_path(filter: "past") => @played,
              upcoming_events_path => @trial, tournaments_path => @trial, sitemap_path => @trial,
              api_v1_organizer_events_path("loja-teste") => @trial }
    seen = ->(path, event) { path == sitemap_path ? event.slug : event.name }
    both_ways do |on|
      paths.each do |path, event|
        get path
        assert_response :success
        assert_equal on, response.body.include?(seen.call(path, event)), "#{path} #{on}"
      end
      get events_path
      assert_includes response.body, @real.name
    end
  end

  test "an organizer off the site is in no list and no filter; their page opens by link with their events" do
    listed =
      lambda do
        get organizers_path
        page = response.body.include?("Loja Teste")
        get sitemap_path
        [page, response.body.include?("/o/loja-teste")]
      end
    assert_equal [true, true], listed.call
    Events::OnSite.switch(@tester, on: false)
    assert_equal [false, false], listed.call
    get events_path
    assert_no_match(/value="loja-teste"/, response.body)

    get organizer_profile_path("loja-teste")
    assert_response :success
    assert_includes response.body, @trial.name
    assert_select "meta[name=robots][content=noindex]", 1
    get profile_path("loja-teste")
    assert_select "a[href*='/o/loja-teste']", count: 0
  end

  test "an event off the site shows on no organizer's page" do
    Events::OnSite.switch(@trial, on: false)
    get organizer_profile_path("loja-teste")

    assert_not_includes response.body, @trial.name
    assert_select "meta[name=robots]", 0
  end

  test "the feed: no post about it, before or after, and it comes back with it" do
    Post.create!(user: @tester.user, event: @played, kind: "result", body: "Somebody won Played Trial")
    both_ways do |on|
      get feed_path(sort: "new", scope: "everyone", organizer: "loja-teste")
      assert_equal on, response.body.include?("Played Trial")
      assert_equal on, Post.visible.exists?(event: @played)
    end
  end

  test "the metagame, the rankings and the player's profile" do
    both_ways do |on|
      assert_equal on ? 1 : 0, Metagame::Site.new(period: "all").figures[:events]
      Rankings::Rebuild.call
      assert_equal on, RankingContribution.exists?(event_id: @played.id)
      assert_equal on, EloRating.exists?(player: @winner)
      history = Profiles::History.call(user: @winner.user || guest_user(@winner))
      assert_equal on, history.any?
    end
  end

  test "a circuit's standings and page leave out an event off the site, and take it back" do
    circuit = circuits(:standard_circuit)
    [@played, @trial].each { |event| event.update_columns(circuit_id: circuit.id) } # rubocop:disable Rails/SkipsModelValidations
    Circuits::RebuildStandings.call(circuit)
    both_ways do |on|
      assert_equal on, circuit.circuit_standings.exists?(player: @winner), on.inspect
      get circuit_path(circuit)
      assert_equal on, response.body.include?(@trial.name)
      assert_equal on, Circuits::PlayerResults.call(circuit, @winner).any?
    end
  end

  test "a real event organized together with somebody off the site does not name them, nor offers them" do
    EventCollaboration.create!(event: @real, event_organizer: @tester, state: "accepted",
                               invited_by: @real.event_organizer.user)
    sign_in_as @real.event_organizer.user
    offered =
      lambda {
        css_select("[data-collaborations] datalist option").any? do |option|
          option.to_s.include?("Loja Teste")
        end
      }
    [true, false].each do |on|
      Events::OnSite.switch(@tester.reload, on: on)
      get play_event_path(@real.slug)
      assert_equal on, response.body.include?("Loja Teste")
      get events_path
      assert_equal on, response.body.include?('value="loja-teste"')
      get organizer_tournament_staff_index_path(@real)
      assert_equal on, offered.call
    end
  end

  test "a circuit of an organizer off the site is not named by somebody else's event" do
    circuit = Circuit.create!(name: "Circuito Teste", event_organizer: @tester)
    @real.update_columns(circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations
    [true, false].each do |on|
      Events::OnSite.switch(@tester.reload, on: on)
      [events_path, play_event_path(@real.slug)].each do |path|
        get path
        assert_equal on, response.body.include?("Circuito Teste"), "#{path} #{on}"
      end
    end
  end

  test "back on the site, the followers hear of an event still open; and the tester's own Past keeps the record" do
    Events::OnSite.switch(@tester, on: false)
    user = guest_user(@winner)
    sign_in_as user
    get my_events_path(show: "past")
    assert_includes response.body, @played.name
    assert_equal 1, Profiles::History.call(user: user, events: Event.all).size

    @trial.update_columns(followers_told_at: nil) # rubocop:disable Rails/SkipsModelValidations
    assert_enqueued_with(job: Follows::NewEventJob, args: [@trial]) { Events::OnSite.switch(@tester, on: true) }
  end

  test "a circuit of an organizer off the site: in no list, and its own page works with its standings" do
    circuit = Circuit.create!(name: "Circuito Teste", event_organizer: @tester, accepts_requests: true)
    [@played, @trial].each { |event| event.update_columns(circuit_id: circuit.id) } # rubocop:disable Rails/SkipsModelValidations
    perform_enqueued_jobs { Events::OnSite.switch(@tester, on: false) }

    [circuits_path, circuits_path(sort: "name"), circuits_path(sort: "organizer"), sitemap_path,
     events_path].each do |path|
      get path
      assert_not_includes response.body, circuit.name, path
      assert_not_includes response.body, circuit.id, path
    end
    get circuit_path(circuit)
    assert_includes response.body, @trial.name
    assert_select "meta[name=robots][content=noindex]", 1
    assert circuit.circuit_standings.exists?(player: @winner)
  end

  test "nobody who follows the organizer is told, and a ticket there takes no other ticket away" do
    @tester.update!(hidden_by_admin: true)

    assert_not @trial.reload.open_to_everyone?
    assert_no_enqueued_jobs(only: Follows::NewEventJob) { @trial.update!(name: "Trial Cup 2") }
    assert_not_includes Tournament.shown, @trial
  end

  test "the event works for whoever has the link: its page, registering, My events, the organizer's desk" do
    both_ways do |on|
      get play_event_path(@trial.slug)
      assert_response :success
      assert_select "meta[name=robots][content=noindex]", on ? 0 : 1
    end
    Events::OnSite.switch(@tester, on: false)
    sign_in_as users(:player_one)
    assert_difference -> { @trial.event_participants.count }, 1 do
      post tournament_event_participants_path(@trial), params: { event_participant: { accepted_terms: "1" } }
    end
    get my_events_path
    assert_includes response.body, @trial.name

    sign_in_as @tester.user
    get organizer_tournament_path(@trial)
    assert_response :success
    assert_select "[data-desk-unlisted]", 1
  end

  test "an admin switches both, one button each, written in the audit; nobody else" do # rubocop:disable Metrics/BlockLength
    sign_in_as users(:player_one)
    patch on_site_admin_event_path(@trial, to: "off")
    assert_response :not_found
    patch admin_on_site_organizer_path(@tester, to: "off")
    assert_response :not_found
    assert_not @trial.reload.hidden_by_admin

    sign_in_as users(:admin_user)
    get admin_events_path
    assert_select "tr[data-event='#{@trial.id}'] button[data-on-site=on]", 1
    patch on_site_admin_event_path(@trial, to: "off", filters: { q: "Trial" })
    assert_redirected_to admin_events_path(q: "Trial")
    assert @trial.reload.hidden_by_admin
    follow_redirect!
    assert_select "tr[data-event='#{@trial.id}'] button[data-on-site=off]", 1

    patch admin_on_site_organizer_path(@tester, to: "off")
    assert_redirected_to admin_organizers_path
    %w[en pt es].each do |locale|
      get admin_events_path(locale: locale)
      assert_select "tr[data-event='#{@trial.id}'] [data-on-site=organizer]", 1
      get admin_organizers_path(locale: locale)
      assert_select "tr[data-organizer='#{@tester.id}'] button[data-on-site=off]", 1
      assert_no_match(/translation[ _]missing/i, response.body)
    end
    patch admin_on_site_organizer_path(@tester, to: "on")
    assert_not @tester.reload.hidden_by_admin?
    assert @trial.reload.hidden_by_admin, "the event's own switch stays as it was"
    assert_equal({ "event_off_site" => 1, "organizer_off_site" => 1, "organizer_on_site" => 1 },
                 AuditEvent.where("action LIKE '%_site'").group(:action).count)
  end

  test "an organizer cannot switch themselves back on" do
    @tester.update!(hidden_by_admin: true)
    @trial.update!(hidden_by_admin: true)
    sign_in_as @tester.user
    patch organizer_about_path, params: { event_organizer: { name: "Loja", hidden_by_admin: "0" } }
    patch organizer_tournament_path(@trial), params: { tournament: { name: "Outro", hidden_by_admin: "0" } }

    assert @tester.reload.hidden_by_admin?
    assert @trial.reload.hidden_by_admin
  end

  private

  # On, then off and on again by the event's own button, then the same by the organizer's.
  def both_ways
    yield true
    states = [false, true]
    [[@trial, @played], [@tester]].each do |records|
      states.each do |on|
        perform_enqueued_jobs { records.each { |record| Events::OnSite.switch(record.reload, on: on) } }
        yield on
      end
    end
  end

  def coming(name, organizer)
    TournamentBuilder.build(players: 0, organizer: organizer, state: :registration_open).tap do |event|
      event.update!(name: name, start_time: 10.days.from_now, end_time: 10.days.from_now + 8.hours)
    end
  end

  def sign_in_as(user)
    delete session_path
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def guest_user(player)
    User.create!(name: "Winner", email_address: "winner@example.com", password: "password123").tap do |user|
      user.player&.destroy
      player.update!(user: user)
      user.reload
    end
  end
end
