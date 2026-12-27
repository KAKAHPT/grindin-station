# frozen_string_literal: true

require "test_helper"

# Lists and pages that told something no longer true (general review, 2026-12-22).
class EventStatesOnListsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
  end

  def sign_in_as(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def over!
    @event.update_columns(start_time: 3.days.ago, end_time: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
  end

  test "an event past its end takes no registration and says closed everywhere" do
    over!
    closed = I18n.t("play.events.state.registration_closed")

    assert_raises(Registrations::Closed) { Registrations::Enroll.call(event: @event.reload, player: players(:player_one)) }
    get play_event_path(@event.slug)
    assert_select "[data-registration] form", count: 0
    assert_select "[data-registration] a[href*=session]", count: 0
    assert_match closed, response.body
    assert_no_match I18n.t("play.events.state.registration_open"), response.body

    get events_path(filter: "past")
    assert_match closed, response.body
    assert_select "[data-state-line=registration_open]", count: 0
  end

  test "a date still to be announced never closes registration" do
    over!
    @event.update_columns(date_tba: true) # rubocop:disable Rails/SkipsModelValidations

    assert_predicate @event.reload, :accepts_registrations?
  end

  test "the registration card offers the waiting list while others wait, even with a free place" do
    @event.update!(maximum_participants: 4, waitlist_enabled: true)
    Registrations::Enroll.call(event: @event, player: players(:player_one))
    @event.event_participants.enrolled.first.update_columns(dropped: true) # rubocop:disable Rails/SkipsModelValidations
    sign_in_as(users(:player_two))

    get play_event_path(@event.slug)

    assert_select "[data-registration] button", text: I18n.t("play.events.join_waitlist")
  end

  test "a suspended organizer's unfinished events leave the lists, the finished ones stay" do
    done = TournamentBuilder.build(players: 4, organizer: @organizer, state: :finished)
    handle = @organizer.user.handle || @organizer.user.tap { |user| user.update!(handle: "orga") }.handle
    @organizer.update!(suspended_at: Time.current)

    [events_path, events_path(filter: "past"), organizer_profile_path(handle)].each do |path|
      get path
      assert_response :success
      assert_no_match(%r{/t/#{@event.slug}\b}, response.body, path)
    end
    assert_match done.slug, response.body

    get organizers_path
    assert_no_match(%r{/o/#{handle}\b}, response.body)
  end

  test "a suspended organizer's running event and circuit final are not offered to their players either" do
    circuit = circuits(:standard_circuit)
    player = @event.event_participants.first.player.user
    @event.update_columns(state: "swiss") # rubocop:disable Rails/SkipsModelValidations
    circuit.update_columns(final_event_id: @event.id) # rubocop:disable Rails/SkipsModelValidations
    sign_in_as(player)
    [events_path, tournaments_path].each do |path|
      get path
      assert_match(%r{/t/#{@event.slug}\b}, response.body, path)
    end

    @organizer.update!(suspended_at: Time.current)
    [events_path, tournaments_path, circuit_path(circuit)].each do |path|
      get path
      assert_no_match(%r{/t/#{@event.slug}\b}, response.body, path)
    end
  end

  test "a league past its end takes nobody new, also in play" do
    league = LeagueBuilder.build(players: 2, organizer: @organizer, state: :play)
    assert_predicate league, :accepts_registrations?

    league.update_columns(start_time: 9.days.ago, end_time: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    assert_raises(Registrations::Closed) { Registrations::Enroll.call(event: league.reload, player: players(:player_one)) }
  end

  test "an organizer can be followed with the feed off too" do
    handle = @organizer.user.handle || @organizer.user.tap { |user| user.update!(handle: "orga") }.handle
    Follow.create!(follower: users(:player_one), followed: @organizer.user)
    get organizer_profile_path(handle)
    assert_select "[data-organizer-actions]"
    assert_select "[data-stat=followers]"

    Features.switch!(:feed, false)
    get organizer_profile_path(handle)
    assert_response :success
    assert_select "[data-organizer-actions]"
    assert_select "[data-stat=followers]"
  end

  test "the country is picked from the list, one that does not exist is refused" do
    @event.country = "PO"
    assert_not @event.valid?
    @event.country = "PT"
    assert_predicate @event, :valid?

    @event.update_columns(country: "PO") # rubocop:disable Rails/SkipsModelValidations
    assert_predicate @event.reload.tap { |event| event.name = "Another name" }, :valid?

    sign_in_as(users(:organizer_user))
    get edit_organizer_tournament_path(@event)
    assert_select "select[name='tournament[country]'] option[value=PT]"
    get new_organizer_league_path
    assert_select "select[name='league[country]'] option[value=PT]"
  end

  test "an organizer whose profile holds a country that does not exist still creates events" do
    @organizer.user.update_columns(country: "PO") # rubocop:disable Rails/SkipsModelValidations
    event = Tournament.create!(name: "Sem país", event_organizer: @organizer, start_time: 1.day.from_now,
                               end_time: 2.days.from_now)
    assert_nil event.country
  end

  test "hidden standings show nobody's place" do
    TournamentBuilder.build(players: 8, organizer: @organizer).tap do |event|
      event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0 })
      event.update_columns(hide_standings_until_finished: true) # rubocop:disable Rails/SkipsModelValidations
      entry = event.event_participants.first
      entry.player.user.update!(password: "password123", confirmed_at: Time.current)
      sign_in_as(entry.player.user)

      get play_pairings_path(event.slug)
      assert_response :success
      assert_select "[data-standings-me]", count: 0

      get play_standing_player_path(event.slug, entry)
      assert_response :success
      assert_no_match I18n.t("play.path.stats.place"), response.body

      event.update_columns(hide_standings_until_finished: false) # rubocop:disable Rails/SkipsModelValidations
      get play_pairings_path(event.slug)
      assert_select "[data-standings-me]"
    end
  end
end
