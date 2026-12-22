# frozen_string_literal: true

require "test_helper"

# An event's own time zone on its form and pages (owner, 2026-12-22).
class EventTimeZoneTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per page
  SAO_PAULO = "America/Sao_Paulo"

  setup do
    @organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 1, organizer: @organizer, state: :registration_open)
    @event.update!(time_zone: "Europe/Madrid", start_time: "2027-01-20T10:00", end_time: "2027-01-20T20:00")
  end

  def sign_in(user = @organizer.user)
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  test "a new event starts in the zone of the organizer's country" do
    @organizer.user.update!(country: "BR")
    sign_in
    [new_organizer_tournament_path, new_organizer_league_path].each do |form|
      get form
      assert_select "select[name$='[time_zone]'] option[selected][value=?]", SAO_PAULO
      assert_select "select[name$='[time_zone]'] optgroup:first-of-type option[value='America/Manaus']"
    end
    @organizer.user.update!(country: nil)
    get new_organizer_tournament_path
    assert_select "select[name$='[time_zone]'] option[selected][value='Europe/Lisbon']"
  end

  test "the form's hours are read in its zone, for a tournament and a league" do
    sign_in
    common = { time_zone: SAO_PAULO, start_time: "2027-01-10T10:00", end_time: "2027-01-10T20:00",
               registration_opens_at: "2027-01-05T18:00", country: "BR" }
    post organizer_tournaments_path, params: { tournament: { name: "Copa Paulista", **common } }
    post organizer_leagues_path, params: { league: { name: "Liga Paulista", wager_percentage: 10, **common } }
    [Tournament.find_by!(name: "Copa Paulista"), League.find_by!(name: "Liga Paulista")].each do |event|
      assert_equal [Time.utc(2027, 1, 10, 13), Time.utc(2027, 1, 10, 23), Time.utc(2027, 1, 5, 21)],
                   [event.start_time, event.end_time, event.registration_opens_at]
    end
  end

  test "a zone picked by hand stays after a refused form, whatever the country does next" do
    sign_in
    get new_organizer_tournament_path
    assert_select "[data-event-zone-follow-value=true]"
    post organizer_tournaments_path, params: { tournament: { name: "", country: "BR", time_zone: "America/Manaus" } }
    assert_response :unprocessable_content
    assert_select "[data-event-zone-follow-value=false] option[selected][value='America/Manaus']"
  end

  test "the season is the year of the event's own day" do
    @event.update!(time_zone: SAO_PAULO, start_time: "2027-12-31T22:00", end_time: "2027-12-31T23:30")
    circuit = Circuit.create!(name: "Paulista", event_organizer: @organizer)
    @event.update_columns(circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations
    assert_equal({ circuit.id => 2027 }, Circuit.card_figures(Event.where(id: @event.id))[:seasons])
    later = TournamentBuilder.build(players: 0, organizer: @organizer, state: :registration_open)
    later.update!(start_time: "2028-05-01T10:00", end_time: "2028-05-01T20:00")
    { 2027 => @event, 2028 => later }.each do |season, event|
      get events_path(season: season)
      assert_select "a[href*='/t/#{event.slug}']"
      assert_select "a[href*='/t/#{([@event, later] - [event]).first.slug}']", count: 0
    end
  end

  test "changing the zone in Settings keeps the hours typed; changing the country alone moves nothing" do
    sign_in
    get edit_organizer_tournament_path(@event)
    shown = css_select("input[name='tournament[start_time]']").first["value"]
    assert_match(/\A2027-01-20T10:00/, shown)

    patch organizer_tournament_path(@event), params: { tournament: { country: "PT" } }
    assert_equal ["Europe/Madrid", Time.utc(2027, 1, 20, 9)], [@event.reload.time_zone, @event.start_time]
    patch organizer_tournament_path(@event),
          params: { tournament: { time_zone: SAO_PAULO, start_time: shown, end_time: "2027-01-20T20:00" } }
    assert_equal Time.utc(2027, 1, 20, 13), @event.reload.start_time
    assert_equal 10, @event.start_time.hour
  end

  test "an event outside the site's zone names it wherever an hour is shown, a Lisbon one never does" do
    sign_in
    pages = [play_event_path(@event.slug, locale: :en), organizer_tournament_path(@event, locale: :en),
             organizer_root_path(locale: :en), admin_or_events_path]
    pages.each do |page|
      get page
      assert_response :success
      assert_includes response.body, "local time, Madrid", page
    end
    get play_event_path(@event.slug, locale: :pt)
    assert_select "[data-about] time[datetime^='2027-01-20T10:00:00+01:00']"
    assert_includes response.body, "hora local, Madrid"

    @event.update!(time_zone: "Europe/Lisbon")
    pages.each do |page|
      get page
      assert_no_match(/local time,/, response.body, page)
    end
  end

  test "the player's pages name it too" do
    @event.update!(self_check_in_enabled: true)
    sign_in(@event.event_participants.first.player.user)
    [my_events_path(locale: :en), my_events_path(locale: :en, view: "grid"), events_path(locale: :en, view: "list"),
     events_path(locale: :en)].each do |page|
      get page
      assert_includes response.body, "local time, Madrid", page
    end
  end

  test "the event's banner names the zone once, though it shows the check-in hour too" do
    @event.update!(self_check_in_enabled: true)
    sign_in(@event.event_participants.first.player.user)
    get play_event_path(@event.slug, locale: :en)
    head = css_select(".evhead").first.text
    assert_match(/check-in opens .*07:00/i, head)
    assert_equal 1, head.scan(/local time, Madrid/i).size, head
  end

  test "a page's other hours are the event's, and the next page's are its own again" do
    entry = @event.event_participants.first
    @event.update_columns(time_zone: SAO_PAULO, state: Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations
    entry.update!(checked_in_at: Time.utc(2027, 1, 20, 13, 5))
    sign_in
    get organizer_tournament_event_participants_path(@event, layout: "application")
    assert_match(/>10:05</, response.body)
    assert_equal "Lisbon", Time.zone.name
    get "/t/no-such-event"
    assert_equal "Lisbon", Time.zone.name
  end

  test "a league player suspended until a day is so to that day's end in the league's place" do
    league = LeagueBuilder.build(players: 1, organizer: @organizer, state: :play)
    league.update!(time_zone: SAO_PAULO, end_time: 2.months.from_now)
    entry = league.event_participants.first
    sign_in
    day = 5.days.from_now.to_date
    patch organizer_league_player_suspension_path(league, entry),
          params: { days: "date", until: day.iso8601, reason: "Late" }
    ends = entry.reload.suspended_until.in_time_zone(SAO_PAULO)
    assert_equal [day, 23], [ends.to_date, ends.hour]
  end

  test "a league's calendar entry names the zone of the hours it writes, on its own days" do
    league = LeagueBuilder.build(players: 0, organizer: @organizer)
    league.update!(time_zone: SAO_PAULO, start_time: "2027-03-01T22:00", end_time: "2027-04-30T23:00")
    get calendar_league_path(league.slug, locale: :en)
    entry = response.body.gsub("\r\n ", "")
    assert_includes entry, "DTSTART;VALUE=DATE:20270301"
    assert_includes entry, "DTEND;VALUE=DATE:20270501"
    assert_match(/DESCRIPTION:.*22:00.*23:00 \(local time\\, São Paulo\)/, entry)
    league.update!(time_zone: "Europe/Lisbon")
    get calendar_league_path(league.slug, locale: :en)
    assert_no_match(/local time/, response.body)
  end

  test "no zone in the header while the date is to be announced" do
    @event.update!(date_tba: true)
    get play_event_path(@event.slug, locale: :en)
    assert_select ".evhead", text: /local time/, count: 0
  end

  test "a deck card drawn from an event's page keeps the site's hour" do
    travel_to(Time.utc(2027, 1, 20, 13, 5)) do
      Time.use_zone(SAO_PAULO) do
        assert_includes ApplicationController.helpers.deck_updated(Time.current), "13:05"
      end
    end
  end

  test "search engines get the event's moment and offset" do
    get play_event_path(@event.slug)
    assert_match(/"startDate":"2027-01-20T10:00:00\+01:00"/, response.body)
  end

  test "a copy keeps the zone and the local hour across the change to summer time" do
    travel_to(Time.utc(2027, 1, 21)) { @copy = Events::Copy.build(@event) }
    assert_equal "Europe/Madrid", @copy.time_zone
    travel_to(Time.utc(2027, 6, 1)) { @copy = Events::Copy.build(@event) }
    assert_equal [10, "+02:00"], [@copy.start_time.hour, @copy.start_time.formatted_offset]
  end

  test "the site admin corrects the hours in the event's zone" do
    sign_in(users(:admin_user))
    get admin_event_path(@event, locale: :en)
    assert_select "[data-admin-event-zone]", text: "local time, Madrid"
    patch admin_event_path(@event), params: { event: { start_time: "2027-01-20T11:00", end_time: "2027-01-20T20:00" } }
    assert_equal Time.utc(2027, 1, 20, 10), @event.reload.start_time
  end

  test "the preview shows the hour typed and the zone" do
    sign_in
    get preview_organizer_tournaments_path(locale: :en),
        params: { tournament: { name: "New", time_zone: SAO_PAULO, start_time: "2027-01-10T10:00",
                                end_time: "2027-01-10T20:00" } }
    assert_includes response.body, "10:00"
    assert_includes response.body, "local time, São Paulo"
  end

  test "the invitation e-mail names the zone" do
    invitation = EventInvitation.create!(event: @event, user: users(:player_eight), invited_by: @organizer.user)
    mail = InvitationsMailer.invited(invitation)
    [mail.html_part, mail.text_part].each do |part|
      assert_includes part.decoded, "10:00 (local time, Madrid)"
    end
  end

  private

  def admin_or_events_path = events_path(locale: :en, view: "list")
end
