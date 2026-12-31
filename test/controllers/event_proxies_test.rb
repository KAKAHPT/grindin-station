# frozen_string_literal: true

require "test_helper"

# Whether an event takes proxies: 100 % or some of the deck, with its policy in the organizer's words.
class EventProxiesTest < ActionDispatch::IntegrationTest
  POLICY = "Up to 15 proxies.\nCommanders must be real cards."

  setup do
    @organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 4, organizer: @organizer)
    @league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
  end

  test "an event says nothing about proxies until its organizer does" do
    { @event => event_page(@event), @league => league_path(@league.slug) }.each do |event, page|
      assert_equal [false, "full", nil], [event.proxy_friendly, event.proxies, event.proxy_policy]
      get page
      assert_response :success
      assert_select "[data-event-proxies]", 0
      event.update!(proxy_policy: "Written, and then turned off")
      get page
      assert_select "[data-event-proxies]", 0
    end
  end

  test "both pages say how many, then the policy as written, never as code" do
    { @event => event_page(@event), @league => league_path(@league.slug) }.each do |event, page|
      event.update!(proxy_friendly: true)
      get page
      assert_select "[data-about] [data-event-proxies]", text: "100% proxies allowed"
      event.update!(proxies: "partial", proxy_policy: "#{POLICY} <b>Ask</b>")
      get page
      assert_select "[data-event-proxies]", text: /\ASome proxies allowed\s+Up to 15 proxies\.\s*Commanders/
      assert_select "[data-event-proxies] b", 0
      assert_select "[data-event-proxies] br", 1
    end
  end

  test "the page speaks the reader's language" do
    @event.update!(proxy_friendly: true, proxies: "partial")
    get event_page(@event), params: { locale: "pt" }
    assert_select "[data-event-proxies]", text: "Alguns proxies permitidos"
    get event_page(@event), params: { locale: "es" }
    assert_select "[data-event-proxies]", text: "Se permiten algunos proxies"
  end

  test "both forms have it and save it" do
    log_in users(:organizer_user)
    { @event => [edit_organizer_tournament_path(@event), organizer_tournament_path(@event), :tournament],
      @league => [organizer_league_path(@league, tab: "edit"), organizer_league_path(@league), :league] }
      .each do |event, (form, address, key)|
        patch address, params: { key => { proxy_friendly: "1", proxies: "partial", proxy_policy: POLICY } }
        event.reload
        assert_equal [true, "partial", POLICY], [event.proxy_friendly, event.proxies, event.proxy_policy]
        get form
        assert_select "[data-proxy-fields] input.switch[name='#{key}[proxy_friendly]'][checked]"
        assert_select "[data-proxy-fields] input[type=radio][name='#{key}[proxies]'][value=partial][checked]"
        assert_select "[data-proxy-fields] textarea[name='#{key}[proxy_policy]']", text: /Up to 15/
      end
  end

  test "a new tournament and a new league are made with it" do
    log_in users(:organizer_user)
    get new_organizer_tournament_path
    assert_select "[data-proxy-fields] input[type=radio][value=full][checked]"
    dates = { start_time: 2.weeks.from_now, end_time: 3.weeks.from_now }
    proxies = { proxy_friendly: "1", proxies: "partial", proxy_policy: "Ten cards" }
    post organizer_tournaments_path, params: { tournament: { name: "Harbour Cup", **dates, **proxies } }
    post organizer_leagues_path, params: { league: { name: "Harbour League", **dates, **proxies } }
    [Tournament.find_by!(name: "Harbour Cup"), League.find_by!(name: "Harbour League")].each do |event|
      assert_equal [true, "partial", "Ten cards"], [event.proxy_friendly, event.proxies, event.proxy_policy]
    end
  end

  test "a copy keeps it and the preview shows it" do
    settings = { proxy_friendly: true, proxies: "partial", proxy_policy: "Ten cards" }
    [@event, @league].each do |event|
      event.update!(settings)
      copy = Events::Copy.build(event)
      assert_equal(settings.values, settings.keys.map { |name| copy.public_send(name) })
    end
    log_in users(:organizer_user)
    get preview_organizer_tournament_path(@event), params: { tournament: { proxies: "full", proxy_policy: "Any card" } }
    assert_select "[data-event-proxies]", text: /100% proxies allowed\s+Any card/
    get preview_organizer_leagues_path, params: { league: { name: "New", **settings } }
    assert_select "[data-event-proxies]", text: /Some proxies allowed\s+Ten cards/
  end

  test "a choice that is not one, or a text too long, is refused in words" do
    @event.proxies = "half"
    assert_not @event.valid?
    @event.assign_attributes(proxies: "full", proxy_policy: "a" * 501)
    assert_not @event.valid?
    @event.proxy_policy = "  Ten\r\ncards  "
    assert_predicate @event, :valid?
    assert_equal "Ten\ncards", @event.proxy_policy
    @event.proxy_policy = "  "
    assert_nil @event.proxy_policy
  end

  private

  def log_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def event_page(event) = "/t/#{event.slug}"
end
