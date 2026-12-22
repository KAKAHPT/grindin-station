# frozen_string_literal: true

require "test_helper"

# "Add to calendar" (owner, 2026-12-22): the file and where its link shows.
class EventCalendarsTest < ActionDispatch::IntegrationTest
  include RateLimitStore

  ANDROID = "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 Chrome/130 Mobile Safari/537.36"

  setup do
    @organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 1, organizer: @organizer, state: :registration_open)
    @event.update!(start_time: 5.days.from_now, end_time: 5.days.from_now + 8.hours)
    @league = LeagueBuilder.build(players: 0, organizer: @organizer)
  end

  def sign_in(user)
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  test "anyone opens the file of a tournament and of a league" do
    get play_calendar_path(@event.slug)
    assert_response :success
    assert_equal "text/calendar", response.media_type
    assert_match(/\Ainline; filename="#{@event.slug}\.ics"/, response.headers["Content-Disposition"])
    assert_equal "noindex", response.headers["X-Robots-Tag"]
    assert_no_match(/public/, response.headers["Cache-Control"])
    assert_includes response.body, "URL:#{play_event_url(@event.slug)}"
    get calendar_league_path(@league.slug)
    assert_includes response.body, "BEGIN:VEVENT"
  end

  test "a hidden event, or one without a date, has no file" do
    @event.update_columns(date_tba: true) # rubocop:disable Rails/SkipsModelValidations
    get play_calendar_path(@event.slug)
    assert_response :not_found
    @event.update_columns(date_tba: false, state: Tournament.states[:draft]) # rubocop:disable Rails/SkipsModelValidations
    get play_calendar_path(@event.slug)
    assert_response :not_found
  end

  test "an older link leads to the same file" do
    old = @event.slug
    old_league = @league.slug
    @event.update!(slug: "new-cup")
    @league.update!(slug: "new-league")

    get "/t/#{old}/calendar.ics?locale=pt"
    assert_redirected_to "/t/new-cup/calendar.ics?locale=pt"
    get "/leagues/#{old_league}/calendar.ics"
    assert_redirected_to "/leagues/new-league/calendar.ics"
    get "/leagues/#{old_league}?tab=standings"
    assert_redirected_to "/leagues/new-league?tab=standings"
  end

  test "too many requests are refused" do
    with_memory_rate_limit_store do
      120.times { get play_calendar_path(@event.slug) }
      assert_response :success
      get play_calendar_path(@event.slug)
      assert_response :too_many_requests
    end
  end

  test "the event page offers it beside the date; Android gets Google Calendar" do
    [play_event_path(@event.slug, locale: :en), league_path(@league.slug, locale: :en)].each do |page|
      get page
      link = "a[data-add-to-calendar=file][data-turbo=false]:not([target]):not([download])"
      assert_select link, text: "Add to calendar"
      assert_select ".max-sm\\:hidden a[data-add-to-calendar=google]", text: "Google Calendar"
      get page, headers: { "User-Agent" => ANDROID }
      assert_select "a[data-add-to-calendar]", count: 1
      assert_select "a[data-add-to-calendar=google][href^=?]", "https://calendar.google.com/", text: "Add to calendar"
    end
  end

  test "no link without a date, once it is over, nor on the organizer's preview of a new event" do
    @event.update_columns(date_tba: true) # rubocop:disable Rails/SkipsModelValidations
    get play_event_path(@event.slug)
    assert_select "a[data-add-to-calendar]", count: 0
    @event.update_columns(date_tba: false, state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    get play_event_path(@event.slug)
    assert_select "a[data-add-to-calendar]", count: 0

    sign_in(@organizer.user)
    get preview_organizer_tournaments_path, params: { tournament: { name: "New", start_time: 1.week.from_now,
                                                                    end_time: 2.weeks.from_now } }
    assert_response :success
    assert_select "a[data-add-to-calendar]", count: 0
  end

  test "the preview of an event with its end left blank opens, without a link" do
    sign_in(@organizer.user)
    get preview_organizer_tournament_path(@event), params: { tournament: { end_time: "" } }
    assert_response :success
    assert_select "a[data-add-to-calendar]", count: 0
  end

  test "a registered player has it beside Drop, not on the waiting list" do
    entry = @event.event_participants.first
    sign_in(entry.player.user)
    get play_event_path(@event.slug)
    assert_select "#you a[data-add-to-calendar=file]"
    entry.update_columns(waitlisted: true, waitlist_position: 1) # rubocop:disable Rails/SkipsModelValidations
    get play_event_path(@event.slug)
    assert_select "#you a[data-add-to-calendar]", count: 0
  end
end
