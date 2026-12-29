# frozen_string_literal: true

require "test_helper"

class EmbedsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include FeedTournament

  setup do
    @organizer = event_organizers(:standard_organizer)
    @organizer.user.update!(handle: "coimbra-cup", password: "password123")
  end

  test "the next events, on anybody's site: no cookie, any frame, links in a new tab" do
    event = coming("Friday Commander")
    get embed_organizer_path(@organizer.id)

    assert_response :success
    assert_open_box
    assert_select "base[target=_blank]", 1
    assert_select "script", 0
    assert_select "[data-embed-event='#{event.slug}'] a.go[href=?]", "http://www.example.com/t/#{event.slug}",
                  "Register"
    assert_select "[data-embed-event='#{event.slug}']", /0 of 32 registered/
    assert_select "footer a[href='http://www.example.com/']", "Grindin Station"
  end

  test "its language comes from the address only" do
    coming("Friday Commander")
    get embed_organizer_path(@organizer.id, lang: "pt"), headers: { "Cookie" => "locale=es" }

    assert_select "html[lang=pt] a.go", "Inscrever"
    assert_nil response.headers["Set-Cookie"]
    get embed_organizer_path(@organizer.id, lang: "xx", locale: "pt")

    assert_select "html[lang=en]", 1
    assert_nil response.headers["Set-Cookie"]
  end

  test "its links open the site in the box's language" do
    event = coming("Friday Commander")
    get embed_organizer_path(@organizer.id, lang: "pt")

    assert_select "a.go[href=?]", "http://www.example.com/t/#{event.slug}?locale=pt"
    assert_select "footer a[href=?]", "http://www.example.com/?locale=pt"
  end

  test "asked for as anything but a page, it is the box all the same" do
    build_feed_tournament
    { embed_tournament_path(@t.slug) => :success, "/embed/t/nothing" => :not_found,
      embed_organizer_path(@organizer.id) => :success }.each do |path, status|
      get path, headers: { "Accept" => "application/json" }

      assert_response status
      assert_equal "text/html", response.media_type
      get "#{path}.json"

      assert_equal "text/html", response.media_type
    end
  end

  test "drafts, unlisted, over and off the site stay out, for their own organizer too" do
    Event.where(event_organizer: @organizer).update_all(unlisted: true) # rubocop:disable Rails/SkipsModelValidations
    draft = coming("Draft", state: "draft")
    coming("Quiet", unlisted: true)
    coming("Off", hidden_by_admin: true)
    sign_in(@organizer.user)
    get embed_organizer_path(@organizer.id)

    assert_select "[data-embed-empty]", "No events to come."
    get embed_tournament_path(draft.slug)

    assert_response :not_found
    assert_select "[data-embed-gone]", 1
  end

  test "a tournament's standings, by an older link too, with no redirect" do
    build_feed_tournament
    slug = @t.slug
    @t.update!(slug: "a-new-link")
    get embed_tournament_path(slug)

    assert_response :success
    assert_open_box
    assert_select "[data-embed-standings] tbody tr", 16
    first = Feeds::Standings.ranked(@t).first

    assert_select "tbody tr:first-child .who", first.name
    assert_select "tbody tr:first-child td:nth-child(3)", first.match_points.to_s
  end

  test "hidden standings are not shown" do
    build_feed_tournament
    @t.update_columns(hide_standings_until_finished: true) # rubocop:disable Rails/SkipsModelValidations
    get embed_tournament_path(@t.slug)

    assert_select "[data-embed-standings]", 0
    assert_select "[data-embed-empty]", /when the event ends/
  end

  test "a league's and a circuit's standings, each only with its module" do
    build_feed_tournament
    player = seated(@round1, 1).first.player
    league = League.create!(name: "League", event_organizer: @organizer, start_time: 1.day.ago,
                            end_time: 10.days.from_now, state: "play", maximum_participants: 16)
    league.event_participants.create!(player: player, accepted_terms: true)
    circuit = Circuit.create!(name: "Tour", event_organizer: @organizer)
    circuit.circuit_standings.create!(player: player, points: 62.5, events_count: 2, events_counted: 2)
    get embed_league_path(league.slug)

    assert_select "[data-embed-standings] tbody tr", 1
    assert_select "tbody td:nth-child(3)", "1000"
    get embed_circuit_path(circuit)

    assert_select "tbody td:nth-child(3)", "62.5"
    { leagues: embed_league_path(league.slug), circuits: embed_circuit_path(circuit) }.each do |name, path|
      [name, :api].each do |off|
        without(off) { get path }

        assert_response :not_found, "#{path} with #{off} off"
      end
    end
  end

  test "nothing of a suspended organizer's circuit or events to come" do
    coming("Friday Commander")
    circuit = Circuit.create!(name: "Tour", event_organizer: @organizer)
    @organizer.update!(suspended_at: Time.current)
    [embed_organizer_path(@organizer.id), embed_circuit_path(circuit)].each do |path|
      get path

      assert_response :not_found
    end
  end

  test "every other page still refuses to be framed" do
    get root_path

    assert_match "frame-ancestors 'none'", response.headers["Content-Security-Policy"]
  end

  test "the developers' page, in each language, names what is on; the sitemap has it" do
    { "en" => "Your key", "pt" => "A tua chave", "es" => "Tu clave" }.each do |locale, title|
      get developers_path(locale: locale)

      assert_response :success
      assert_select "[data-developers] h2", title
    end
    assert_select "[data-api-address]", 11
    without(:circuits) { get developers_path }

    assert_select "[data-api-address]", 9
    get "/sitemap.xml"

    assert_includes response.body, "/developers"
  end

  test "the account and the privacy page say it, only while the module is on" do
    sign_in(@organizer.user)
    get account_path(section: "visibility")

    assert_select "[data-visibility-api]", 1
    get privacy_path

    assert_select "[data-privacy-api]", 1
    without(:api) do
      get account_path(section: "visibility")

      assert_select "[data-visibility-api]", 0
      get privacy_path

      assert_select "[data-privacy-api]", 0
    end
  end

  private

  def sign_in(user)
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def assert_open_box
    assert_match(/frame-ancestors \*/, response.headers["Content-Security-Policy"])
    assert_nil response.headers["X-Frame-Options"]
    assert_nil response.headers["Set-Cookie"]
  end

  def coming(name, state: "registration_open", **attributes)
    Tournament.create!(name: name, event_organizer: @organizer, start_time: 5.days.from_now,
                       end_time: 6.days.from_now, address: "Rua 1, Porto", maximum_participants: 32)
      .tap { |event| event.update_columns(state: Tournament.states[state], **attributes) } # rubocop:disable Rails/SkipsModelValidations
  end

  def without(name)
    Features.settings = Features.settings.merge(name => false)
    yield
  ensure
    Features.settings = nil
  end
end
