# frozen_string_literal: true

require "test_helper"

# /events filters (spec M13 D12–D13): search, season, country, organizer and format as URL params over the lists.
class EventsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @organizer = event_organizers(:standard_organizer)
    other_user = User.create!(name: "Porto Org", handle: "porto-org", password: "password123",
                              email_address: "porto-org-#{SecureRandom.hex(3)}@example.com")
    @other = EventOrganizer.create!(user: other_user)
  end

  # The list's "not finished" condition was merged over the "not draft or canceled" one (a merge keeps only the last
  # condition on a column), so drafts and canceled events showed to everyone (found 2026-12-06).
  test "draft and canceled events are never listed, upcoming or past, tournaments or leagues" do
    shown = upcoming("Shown Cup")
    hidden =
      { draft: :draft, canceled: :canceled }.flat_map do |name, state|
        [upcoming("#{name} soon"), upcoming("#{name} gone", start: 3.days.ago)].each do |event|
          event.update_column(:state, Tournament.states[state]) # rubocop:disable Rails/SkipsModelValidations
        end
      end
    league = League.create!(name: "Draft league", event_organizer: @organizer, state: :draft,
                            start_time: 1.day.from_now, end_time: 5.days.from_now)

    [events_path, events_path(view: "list"), events_path(filter: "past"), leagues_path,
     events_path(sort: "name")].each do |path|
      get path

      hidden.each do |event|
        assert_select "[data-upcoming-event=?]", event.slug, { count: 0 }, "#{event.name} on #{path}"
      end
      assert_select "[data-upcoming-event=?]", league.slug, { count: 0 }, "draft league on #{path}"
    end
    get events_path
    assert_listed shown
  end

  test "an event past its start and before its end stays listed: a league open for weeks, a late tournament" do
    late = upcoming("Late Cup", start: 1.hour.ago)
    league = League.create!(name: "Running league", event_organizer: @organizer, state: :registration_open,
                            start_time: 2.days.ago, end_time: 5.days.from_now)
    over = upcoming("Over Cup", start: 3.days.ago)

    get events_path
    assert_listed late, league
    assert_not_listed over

    get leagues_path
    assert_listed league

    get events_path(filter: "past")
    assert_listed over
    assert_not_listed late, league
  end

  test "country=PT lists only the Portuguese events" do
    pt = upcoming("Lisbon Cup", country: "PT")
    es = upcoming("Madrid Cup", country: "ES")

    get events_path(country: "PT")

    assert_response :success
    assert_listed pt
    assert_not_listed es, events(:medium_tournament), leagues(:standard_league)
    assert_select "[data-filter-chips] [data-chip]", text: /Country\s+Portugal/
  end

  test "an unknown country is ignored and lists every event, the ones without a country too" do
    pt = upcoming("Lisbon Cup", country: "PT")

    get events_path(country: "XX")

    assert_listed pt, events(:medium_tournament), leagues(:standard_league)
    assert_select "[data-filter-chips]", count: 0
  end

  test "organizer=<handle> lists only that organizer's events; an unknown handle is ignored" do
    theirs = upcoming("Porto Org Cup", organizer: @other)
    ours = upcoming("Standard Cup")

    get events_path(organizer: "porto-org")
    assert_listed theirs
    assert_not_listed ours, leagues(:standard_league)
    assert_select "[data-chip]", text: /Organizer\s+Porto Org/

    get events_path(organizer: "nobody-here")
    assert_listed theirs, ours
  end

  test "season picks the year of the start among the past events" do
    old = upcoming("Old Cup", start: Time.zone.local(2025, 6, 1))
    recent = upcoming("Recent Cup", start: Time.zone.local(2026, 3, 1))

    get events_path(filter: "past", season: "2025")

    assert_listed old
    assert_not_listed recent
    assert_select "[data-filter-bar] .seg a.seg-on", text: "2025"
    assert_select "[data-filter-bar] .seg a", text: "All"
  end

  test "play=legacy lists only Legacy events, play=multiplayer only pods" do
    legacy = upcoming("Legacy Night", format: "one_v_one", game_format: "legacy")
    modern = upcoming("Modern Night", format: "one_v_one", game_format: "modern")
    pods = upcoming("Pod Night")

    get events_path(play: "legacy")

    assert_listed legacy
    assert_not_listed modern, pods
    assert_select "[data-chip]", text: /Format\s+Legacy/

    get events_path(play: "multiplayer")

    assert_listed pods
    assert_not_listed legacy, modern
  end

  test "without 1v1 the filter still has the multiplayer formats, and every one shows until one is picked" do
    Features.settings = Features.settings.merge(one_v_one: false)
    organizer = event_organizers(:standard_organizer)
    cedh, casual =
      Array.new(2) do
      TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
    end
    casual.update!(game_format: "casual")

    [events_path, circuits_path].each do |path|
      get path
      assert_equal ["All formats", "cEDH", "Bracket 4", "Bracket 3", "Bracket 2", "Bracket 1", "Casual"],
                   css_select("select[name=play] option").map(&:text), path
      assert_select "select[name=play] option[selected]:not([value=''])", 0
      assert_select "select[name=play] optgroup", 0, "one kind needs no groups"
    end

    get events_path(view: "list")
    [cedh, casual].each { |event| assert_select "a[href=?]", play_event_path(event.slug), minimum: 1 }
    get events_path(view: "list", play: "casual")
    assert_select "a[href=?]", play_event_path(casual.slug), minimum: 1
    assert_select "a[href=?]", play_event_path(cedh.slug), 0
    assert_select "[data-filter-chips]", text: /Casual/
    get events_path(view: "list", play: "legacy")
    assert_select "[data-filter-chips]", text: /Legacy/, count: 0
  ensure
    Features.settings = nil
  end

  test "an unknown play is ignored" do
    pods = upcoming("Pod Night")

    get events_path(play: "one_v_one")

    assert_listed pods
    assert_select "[data-filter-chips]", 0
  end

  test "a Legacy ticket names the game format and the match length" do
    duel = upcoming("Legacy Night", format: "one_v_one", game_format: "legacy")

    get events_path

    assert_select "[data-upcoming-event=?] .lp-evr-m", duel.slug, text: /Legacy · Bo3/
  end

  test "q matches the event name or the address" do
    by_name = upcoming("Porto Open")
    by_address = upcoming("Riverside Cup", address: "Rua das Flores, Porto")
    other = upcoming("Lisbon Cup", address: "Rua Augusta, Lisboa")

    get events_path(q: "porto")

    assert_listed by_name, by_address
    assert_not_listed other
  end

  test "the filters combine, the chips show each with a Clear all back to /events" do
    travel_to Time.zone.local(2026, 11, 30) # the season filter needs 2026 dates that are still upcoming
    match = upcoming("Porto Duels", country: "PT", organizer: @other, format: "one_v_one", game_format: "standard",
                                    start: Time.zone.local(2026, 12, 1))
    upcoming("Porto Pods", country: "PT", organizer: @other, start: Time.zone.local(2026, 12, 2))

    get events_path(country: "PT", organizer: "porto-org", season: "2026", play: "standard", q: "porto")

    assert_listed match
    assert_select "[data-upcoming-event]", 1
    assert_select "[data-filter-chips] [data-chip]", 5
    assert_select "[data-filter-chips] a[data-clear-all][href=?]", events_path
    assert_select "a[href*='/events.']", 0 # play, not format: no /events.standard links
    assert_select "[data-chip] a[href=?]",
                  events_path(organizer: "porto-org", season: "2026", play: "standard", q: "porto")
  end

  test "the Upcoming / Past switch and the pagination keep the filters" do
    21.times { |index| upcoming("PT Cup #{index}", country: "PT", from_now: (index + 1).hours) }

    get events_path(country: "PT")

    assert_select "[data-list-filter] a[href=?]", events_path(filter: "past", country: "PT")
    assert_select "nav.pagination a[href*='page=2'][href*='country=PT']"
    assert_select "form[data-filter-bar] select[name=country] option[selected][value=PT]"
  end

  test "the option lists come from the visible events" do
    upcoming("Lisbon Cup", country: "PT", organizer: @other)
    hidden = upcoming("Hidden Cup", country: "ES")
    hidden.update_column(:state, Tournament.states[:draft]) # rubocop:disable Rails/SkipsModelValidations

    get events_path

    assert_select "select[name=country] option", 2 # All countries + PT
    assert_select "select[name=country] option[value=ES]", 0
    assert_select "select[name=organizer] option[value=porto-org]", text: "Porto Org"
    assert_select "select[name=play] option", 1 + Event::PLAYS.size
    assert_select "select[name=play] option[value=legacy]", text: "Legacy"
    assert_select "select[name=play] option[value=multiplayer]", text: "cEDH"
    assert_equal({ "Commander" => Event::POD_PLAYS, "1v1" => Event::PLAYS - Event::POD_PLAYS },
                 css_select("select[name=play] optgroup").to_h do |group|
                   [group["label"], group.css("option").pluck("value")]
                 end)
  end

  test "the featured strip lists the featured events above the filter bar, compact tickets below" do
    featured = upcoming("Spotlight Cup", featured: true)
    plain = upcoming("Plain Cup")

    get events_path

    assert_select "[data-featured-strip] h2", text: "Featured"
    assert_select "[data-featured-strip] [data-featured-event=?] a", featured.slug, text: "Spotlight Cup"
    assert_select "[data-featured-strip] [data-featured-event=?]", plain.slug, count: 0
    assert_operator response.body.index("data-featured-strip"), :<, response.body.index("data-filter-bar")
    assert_select ".lp-evr-lg", 0
    assert_select ".lp-evl-dense .lp-evr"
  end

  test "the next four events to start come first, under Upcoming events, and only without filters" do
    names = %w[Alpha Beta Gamma Delta Epsilon].each_with_index.map { |name, i| upcoming_name(name, i) }

    get events_path

    assert_select "[data-next-up] h2", text: "Upcoming events"
    # Four on phones and tablets; a computer's row adds the next ones as .desk-extra (hidden below 1280 px).
    assert_select "[data-next-up] [data-upcoming-event]:not(.desk-extra)", count: 4
    assert_select "[data-next-up] h3", text: names.first
    assert_select "[data-next-up] [data-upcoming-event]:not(.desk-extra) h3", text: names.last, count: 0
    assert_select "[data-next-up] [data-upcoming-event].desk-extra h3", text: names.last
    assert_select "[data-upcoming-event]:not(.desk-extra)", text: /#{names.last}/, count: 1

    get events_path(q: "Next")

    assert_select "[data-next-up] [data-upcoming-event]", count: 0
  end

  test "the second page goes on where the first one ended, repeating no event" do
    30.times { |i| upcoming("Page #{i}", start: (i + 1).days.from_now) }
    listed =
      [1, 2].map do |number|
        get events_path(page: number)
        css_select("[data-ticket-grid] a[href*='/t/']").pluck("href").map { |href| href[%r{/t/([^/?]+)}, 1] }.uniq
      end
    assert_operator listed[1].size, :>, 2
    assert_empty listed[0] & listed[1]
  end

  # With a whole season listed, Upcoming events took everything and Tournaments had little.
  test "Upcoming events reach 60 days ahead; a later event is under Tournaments" do
    near = upcoming("Near Cup", start: 59.days.from_now)
    far = upcoming("Far Cup", start: 61.days.from_now)

    get events_path
    assert_select "[data-next-up] [data-upcoming-event=?]", near.slug, 1
    assert_select "[data-next-up] [data-upcoming-event=?]", far.slug, 0
    assert_select "[data-upcoming-event=?]", far.slug, 1

    get upcoming_events_path(locale: :en)
    assert_select "[data-upcoming-event=?]", near.slug, 1
    assert_select "[data-upcoming-event=?]", far.slug, 0
    assert_select "body", /starting in the next 60 days/
  end

  # A league among the Upcoming events is not repeated under Leagues either.
  test "a league among the Upcoming events is not listed again under Leagues, and counted once" do
    league = League.create!(name: "Soon league", event_organizer: @organizer, state: :registration_open,
                            start_time: 1.minute.from_now, end_time: 30.days.from_now)

    get events_path

    assert_select "[data-next-up] [data-upcoming-event=?]", league.slug
    assert_select "section[data-ticket-grid]:has(h2:contains('Leagues')) [data-upcoming-event=?]", league.slug, count: 0
    shown = css_select("[data-upcoming-event]").pluck("data-upcoming-event")
    assert_select "form[data-filter-bar]", text: /#{I18n.t('lists.events_count', count: shown.uniq.size)}/
  end

  # A tournament among the Upcoming events is not repeated under
  # Tournaments; with every ECL and Nationals event listed, repeats make no sense.
  test "a tournament among the Upcoming events is not listed again under Tournaments, and counted once" do
    cup = upcoming("Soon Cup", from_now: 2.minutes)

    get events_path

    assert_select "[data-next-up] [data-upcoming-event=?]", cup.slug
    assert_select "section[data-ticket-grid]:has(h2:contains('Tournaments')) [data-upcoming-event=?]", cup.slug,
                  count: 0
    shown = css_select("[data-upcoming-event]").pluck("data-upcoming-event")
    assert_select "form[data-filter-bar]", text: /#{I18n.t('lists.events_count', count: shown.uniq.size)}/
  end

  test "kind narrows the page to tournaments or to leagues" do
    cup = upcoming("Kind Cup")
    league = leagues(:standard_league)

    get events_path(kind: "leagues")

    assert_select "select[name=kind] option[selected][value=leagues]"
    assert_not_listed cup
    assert_listed league

    get events_path(kind: "tournaments")

    assert_listed cup
    assert_not_listed league
  end

  # Only the picture: the name is written on the ticket under it (the name in tiles took room and
  # made the ticket uglier).
  test "an event without a cover gets the automatic banner: card arts only, no name over them" do
    event = upcoming("Campeonato Nacional de Commander Portugal 2027")

    get events_path

    assert_select "[data-next-up] [data-upcoming-event=?] [data-auto-banner]", event.slug do
      assert_select ".lp-evr-flaps", count: 0
      assert_select "*", text: /CAMPEONATO/, count: 0
      assert_select ".lp-evr-auto-art img", count: 12
      # Loaded with the page and decoded off the main thread (lazy arts loaded in the middle of a
      # swipe on a phone and the row stuttered); the same 48 small files serve every banner.
      assert_select ".lp-evr-auto-art img[loading=lazy]", count: 0
      assert_select ".lp-evr-auto-art img[decoding=async]", count: 12
    end
  end

  test "no featured strip when nothing is featured" do
    Event.update_all(featured: false) # rubocop:disable Rails/SkipsModelValidations

    get events_path

    assert_select "[data-featured-strip]", 0
  end

  test "view=list renders rows and is remembered in a cookie; an unknown view is the grid" do
    upcoming("Lisbon Cup", country: "PT")

    get events_path(view: "list")
    assert_select "[data-event-row]"
    assert_select ".lp-evr", 0
    assert_select "[data-view-switch] a[aria-pressed=true]", text: "List"
    assert_equal "list", cookies[:events_view]

    get events_path
    assert_select "[data-event-row]"

    get events_path(view: "weird")
    assert_select "[data-event-row]", 0
    assert_select ".lp-evr"
    assert_equal "list", cookies[:events_view]

    get events_path
    assert_select "[data-event-row]"
  end

  test "a list row shows the banner, the organizer, the count with its bar and Register without opening anything" do
    event = upcoming("Lisbon Cup", country: "PT")
    event.update!(maximum_participants: 8)

    get events_path(view: "list")

    assert_select "[data-event-row][data-upcoming-event='#{event.slug}']" do
      assert_select "details", 0
      assert_select "[data-row-cover] img"
      assert_select "h3 a", text: "Lisbon Cup"
      assert_select "[data-row-when]"
      assert_select "[data-row-count] b", text: "0"
      assert_select "[data-row-bar]"
      assert_select "[data-row-actions] [data-register]"
      assert_select "a", text: "View event", count: 0
      assert_select "a[data-row-hit][aria-hidden=true][href=?]", play_event_path(event.slug)
    end
  end

  test "a list row of an event without a player limit has no capacity bar" do
    event = upcoming("Open Cup", country: "PT")

    get events_path(view: "list")

    assert_select "[data-upcoming-event='#{event.slug}'] [data-row-count]"
    assert_select "[data-upcoming-event='#{event.slug}'] [data-row-bar]", 0
  end

  test "the view cookie is HttpOnly and SameSite=Lax" do
    get events_path(view: "list")

    cookie = Array(response.headers["Set-Cookie"]).join("\n").lines.find { |line| line.start_with?("events_view=") }
    assert_match(/httponly/i, cookie)
    assert_match(/samesite=lax/i, cookie)
  end

  test "the view switch keeps the filters" do
    upcoming("Porto Cup", country: "PT")

    get events_path(country: "PT", q: "porto")

    assert_select "[data-view-switch] a[href=?]", events_path(country: "PT", q: "porto", view: "list"), text: "List"
    assert_select "[data-view-switch] a[href=?][aria-pressed=true]",
                  events_path(country: "PT", q: "porto", view: "grid"), text: "Grid"
  end

  test "sort=organizer orders the tickets by organizer name, sort=name by event name; the default is the date" do
    later = upcoming("Zed Cup", organizer: @organizer, from_now: 20.days)
    theirs = upcoming("Alpha Cup", organizer: @other, from_now: 10.days)
    sooner = upcoming("Mid Cup", organizer: @organizer, from_now: 5.days)

    get events_path(sort: "organizer")
    assert_order theirs, sooner, later
    assert_select "select[name=sort] option[selected][value=organizer]"

    get events_path(sort: "name")
    assert_order theirs, sooner, later

    get events_path
    assert_order sooner, theirs, later
  end

  test "a tournament running now is listed for everyone until it finishes, and not under Past" do
    running = upcoming("Running Cup", start: 12.hours.ago)
    running.update_columns(state: Tournament.states[:swiss], end_time: 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations

    get events_path
    assert_listed running

    get events_path(filter: "past")
    assert_not_listed running

    running.update_column(:state, Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    get events_path
    assert_not_listed running
    get events_path(filter: "past")
    assert_listed running
  end

  test "a tournament finished before its end date is listed under Past, not with the upcoming ones" do
    early = upcoming("Early Cup", start: 3.hours.ago)
    early.update_columns(state: Tournament.states[:finished], end_time: 5.hours.from_now) # rubocop:disable Rails/SkipsModelValidations

    get events_path
    assert_not_listed early

    get events_path(filter: "past")
    assert_listed early
  end

  private

  test "a tournament finished before its dates is past: not in Upcoming events, not in Featured" do
    done = upcoming("Early Done Cup", from_now: 2.days, featured: true)
    done.update_column(:state, Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations

    get events_path
    assert_select "[data-upcoming-event='#{done.slug}']", count: 0
    assert_select "[data-featured-event='#{done.slug}']", count: 0

    get events_path(filter: "past")
    assert_select "[data-upcoming-event='#{done.slug}']"
  end

  # A registration_open tournament of @organizer starting from_now (or at start); attributes: country, format, ...
  def upcoming(name, organizer: @organizer, from_now: 1.day, start: nil, **attributes)
    start ||= from_now.from_now
    event = Tournament.create!(name: name, event_organizer: organizer, state: :draft, start_time: start,
                               end_time: start + 1.day, **attributes)
    event.update_column(:state, Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations
    event
  end

  def upcoming_name(name, index) = upcoming("Next #{name}", from_now: (index + 1).minutes).name

  # A computer's extra Upcoming tickets (.desk-extra, hidden below 1280 px) repeat events listed further down.
  # Listed once: in the Upcoming events row, under running now or in its own section. The computer's Upcoming tickets
  # (.desk-extra) and the sections' copies of them (.desk-dup) show on one screen size each.
  def assert_listed(*events)
    events.each do |event|
      assert_select "[data-upcoming-event=?]:not(.desk-extra)", event.slug, { count: 1 }, "#{event.name} on a phone"
      assert_select "[data-upcoming-event=?]:not(.desk-dup)", event.slug, { count: 1 }, "#{event.name} on a computer"
    end
  end

  # These events come in this order on the page (other listed events ignored).
  def assert_order(*events)
    listed = css_select("[data-upcoming-event]").pluck("data-upcoming-event")
    assert_equal events.map(&:slug), listed & events.map(&:slug)
  end

  def assert_not_listed(*events)
    events.each { |event| assert_select "[data-upcoming-event=?]", event.slug, { count: 0 }, event.name }
  end
end
