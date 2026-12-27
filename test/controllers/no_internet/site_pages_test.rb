# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# Emergency mode on the site's own pages: the organizer's round page, the banner of an event a computer is running, and
# what its players read meanwhile.
class NoInternetSitePagesTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include NoInternetEvent

  LINE = "[data-controller=no-internet-line]"
  BANNER = "[data-no-internet-held]"
  PHONE_BUTTON = "[data-hero-menu] form[data-no-internet-hold]"

  setup do
    @event = running_event(live_counter_enabled: true)
    @round = @event.rounds.first
    @player = @round.pods.order(:number).first.event_participants.first
    @player.player.user.update!(password: "password123")
    @owner = users(:organizer_user)
  end

  teardown { Features.settings = nil }

  test "the round page offers it to organizers and judges, and to nobody else of the staff" do
    { @owner => 1, staff_member(@event, "judge") => 1, staff_member(@event, "scorekeeper") => 0,
      staff_member(@event, "caster") => 0 }.each do |user, count|
      as(user)
      get round_page

      assert_select LINE, count: count
      assert_select "script[type=module][src*='no_internet/round_line']", count: count
      assert_select PHONE_BUTTON, count: count
      assert_select BANNER, count: 0
    end
  end

  test "the line knows the event, the copy's address and the emergency page, which is a page of its own" do
    as(@owner)
    get round_page

    assert_select "#{LINE}[data-turbo-permanent][data-no-internet-line-event-value='#{@event.id}']" \
                  "[data-no-internet-line-copy-value='#{no_internet_event_copy_path(@event)}']"
    assert_select "#{LINE} a[href='/no-internet/##{@event.id}'][data-turbo=false][hidden]", count: 3
    assert_select "#{LINE} [data-no-internet-line-target=state]:not([hidden])", count: 0
  end

  test "its script is on the round page alone" do
    as(@owner)
    [organizer_tournament_path(@event), organizer_tournament_event_participants_path(@event, layout: "application"),
     organizer_tournament_judge_calls_path(@event), play_event_path(@event.slug), root_path].each do |path|
      get path

      assert_response :success
      assert_no_match(/no_internet|no-internet-line/, css_select("script, link").to_s)
    end
  end

  test "signing out removes what this computer was prepared with, and only then is there a script for it" do
    script = "script[type=module][src*='no_internet/forget'][data-no-internet-store*='no_internet/store']"
    as(@owner)
    get root_path
    assert_select script, count: 0
    delete session_path
    follow_redirect!
    assert_select script, count: 1
    get root_path
    assert_select script, count: 0

    Features.settings = Features.settings.merge(no_internet: false)
    as(@owner)
    delete session_path
    follow_redirect!
    assert_nothing_of_it
    # Switched off by an admin, after computers may have been prepared.
    Features.switch!(:no_internet, false)
    as(@owner)
    delete session_path
    follow_redirect!
    assert_select script, count: 1
  end

  test "deleting the account removes it too" do
    as(@player.player.user)
    delete account_path, params: { confirmation: I18n.t("accounts.show.delete_word") }
    follow_redirect!

    assert_select "script[type=module][src*='no_internet/forget']", count: 1
  end

  test "the help says the address that opens without internet" do
    as(@owner)
    get round_page

    assert_select "#{LINE} dialog", text: %r{www\.example\.com/no-internet if this page no longer loads}
  end

  test "no emergency mode for a 1v1 or an event that is over" do
    as(@owner)
    @event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    get round_page

    assert_nothing_of_it
    @event.update_columns(state: Tournament.states[:swiss], format: "one_v_one") # rubocop:disable Rails/SkipsModelValidations
    get round_page

    assert_nothing_of_it
  end

  test "with the module off no page has a word of it" do
    Features.settings = Features.settings.merge(no_internet: false)
    organizer_pages = [round_page, organizer_tournament_path(@event)]
    { @owner => organizer_pages, @player.player.user => player_pages }.each do |user, pages|
      as(user)
      pages.each do |path|
        get path

        assert_response :success
        assert_nothing_of_it
      end
    end
  end

  test "a held event says so on every tab, since when and by whom, and the way back is the organizer's" do
    hold = NoInternet::Hold.take(@event, by: @owner)
    hold.update!(taken_at: Time.utc(2026, 12, 24, 15, 42))
    as(@owner)
    [round_page, organizer_tournament_path(@event), organizer_tournament_staff_index_path(@event)].each do |path|
      get path

      assert_select BANNER, count: 1 do
        assert_select "[data-no-internet-since]", text: "Since 24 Dec, 15:42, by #{@owner.name}."
        assert_select "form[data-no-internet-take-back][action='#{no_internet_event_hold_path(@event)}'] " \
                      "input[name=_method][value=delete]", count: 1
        assert_select "a[href='/no-internet/##{@event.id}'][data-turbo=false]", count: 1
      end
      assert_select "#{LINE}, #{PHONE_BUTTON}", count: 0
    end
    question = css_select("form[data-no-internet-take-back]").first["data-turbo-confirm"]

    assert_equal "The computer has had this event since 24 Dec, 15:42. The site stopped at round 1. If the event " \
                 "goes on here, everything played only on that computer after that is lost.", question
  end

  test "the round page has nothing to press while held, and everything again afterwards" do
    buttons = ["[data-round-close]", "[data-pod-result-target=row]", "[data-action='pod-result#pickDraw']",
               "a[href*='/result'][data-turbo-frame=modal]", "a[href*='/infractions/new']"]
    as(@owner)
    get round_page

    buttons.each { |button| assert_select button, minimum: 1 }
    NoInternet::Hold.take(@event, by: @owner)
    get round_page

    assert_select "[data-name='#{@player.name}']", count: 1
    buttons.each { |button| assert_select button, count: 0 }
    assert_select "[data-round-tool]", count: 3
    NoInternet::Hold.take_back(@event, by: @owner)
    get round_page

    buttons.each { |button| assert_select button, minimum: 1 }
  end

  test "nor are two players of a round not published yet swapped while held" do
    @round.update_columns(published: false, started_at: nil) # rubocop:disable Rails/SkipsModelValidations
    as(@owner)
    get round_page

    assert_select "a[href*='/swap']", count: 8
    NoInternet::Hold.take(@event, by: @owner)
    get round_page

    assert_select "[data-name='#{@player.name}']", count: 1
    assert_select "a[href*='/swap']", count: 0
  end

  test "a judge reads who may take it back; a scorekeeper has no button" do
    NoInternet::Hold.take(@event, by: @owner)
    as(staff_member(@event, "judge"))
    get round_page

    assert_select BANNER, text: /Only an organizer can take it back/
    assert_select "form[data-no-internet-take-back]", count: 0
    assert_select "[data-no-internet-open]", count: 1
    as(staff_member(@event, "scorekeeper"))
    get round_page

    assert_select "#{BANNER} a, #{BANNER} button", count: 0
  end

  test "the banner and the way back stay when the module goes off meanwhile" do
    NoInternet::Hold.take(@event, by: @owner)
    Features.settings = Features.settings.merge(no_internet: false)
    as(@owner)
    get round_page

    assert_select BANNER, count: 1
    delete no_internet_event_hold_path(@event), headers: { "Referer" => "http://www.example.com#{round_page}" }

    assert_redirected_to round_page
    follow_redirect!

    assert_nothing_of_it
  end

  test "a site admin takes the event back from its admin page" do
    NoInternet::Hold.take(@event, by: @owner)
    as(users(:admin_user))
    get admin_event_path(@event)

    assert_select "form[data-no-internet-take-back][data-turbo-confirm*='round 1']", count: 1
    delete no_internet_event_hold_path(@event), headers: { "Referer" => admin_event_url(@event) }

    assert_redirected_to admin_event_url(@event)
    assert_not_predicate @event.reload, :no_internet_held?
    get admin_event_path(@event)

    assert_select "form[data-no-internet-take-back]", count: 0
  end

  test "players read the sentence on every page of the event, in their language, once" do
    as(@player.player.user)
    player_pages.each do |path|
      get path

      assert_select BANNER, count: 0
    end
    NoInternet::Hold.take(@event, by: @owner)
    player_pages.each do |path|
      get path

      assert_select BANNER, count: 1, text: I18n.t("no_internet.held.player")
    end
    post play_judge_calls_path(@event.slug), headers: { "Referer" => play_me_url(@event.slug) }
    follow_redirect!

    assert_select "[data-flash=alert] .notice-text", text: I18n.t("no_internet.held.player")
    assert_select BANNER, count: 1
    get play_event_path(@event.slug, locale: :pt)

    assert_select BANNER, text: I18n.t("no_internet.held.player", locale: :pt)
  end

  test "the room's screen and its clock say it in the place of the tables and the time" do
    pages = { play_screen_path(@event.slug) => ["[data-screen-clock]", ".screen-tables", "[data-screen-progress]"],
              play_timer_path(@event.slug) => [".clock[data-controller=big-timer]"] }
    pages.each do |path, parts|
      get path

      parts.each { |part| assert_select part, count: 1 }
      assert_select BANNER, count: 0
      NoInternet::Hold.take(@event, by: @owner)
      get path

      assert_select BANNER, count: 1, text: I18n.t("no_internet.held.player")
      parts.each { |part| assert_select part, count: 0 }
      assert_select "body", text: /#{Regexp.escape(@event.name)}/
      NoInternet::Hold.take_back(@event, by: @owner)
    end
  end

  test "where it is said how to stop the phones, the two buttons are called what they are called" do
    I18n.available_locales.each do |locale|
      I18n.with_locale(locale) do
        text = I18n.t("no_internet.page.start.phones")

        assert_includes text, I18n.t("organizer.shell.actions")
        assert_includes text, I18n.t("no_internet.site.hold.action")
      end
    end
    as(@owner)
    get round_page

    assert_select "#{LINE} dialog li", text: I18n.t("no_internet.page.start.phones")
  end

  test "My table has nothing to press while held, and everything again afterwards" do
    buttons = "[data-report-buttons], [data-call-judge], [data-counter-report]"
    as(@player.player.user)
    get play_me_path(@event.slug)

    assert_select buttons, minimum: 3
    NoInternet::Hold.take(@event, by: @owner)
    get play_me_path(@event.slug)

    assert_select "[data-table-card]", count: 1
    assert_select "#my_table form", count: 0
    assert_select buttons, count: 0
    get play_pod_report_new_path(@event.slug, @round.pods.order(:number).first)

    assert_redirected_to play_me_path(@event.slug)
    NoInternet::Hold.take_back(@event, by: @owner)
    get play_me_path(@event.slug)

    assert_select buttons, minimum: 3
  end

  test "a reported result cannot be confirmed or contested while held" do
    @event.update!(result_confirmation: "one")
    pod = @round.pods.order(:number).first
    Results::Report.call(pod: pod, participant: @player, type: "Draw", winner: nil, games: nil)
    other = pod.event_participants.where.not(id: @player.id).first
    other.player.user.update!(password: "password123")
    as(other.player.user)
    get play_me_path(@event.slug)

    assert_select "form[action*='/confirm']", count: 1
    assert_select "[data-contest]", count: 1
    NoInternet::Hold.take(@event, by: @owner)
    get play_me_path(@event.slug)

    assert_select "form[action*='/confirm'], [data-contest]", count: 0
  end

  test "My events has no Drop for a held event" do
    as(@player.player.user)
    get my_events_path

    assert_select "[data-my-drop]", count: 1
    NoInternet::Hold.take(@event, by: @owner)
    get my_events_path

    assert_response :success
    assert_select "[data-my-drop]", count: 0
  end

  test "the open pages change by themselves when a computer takes the event and when it comes back" do
    %i[take take_back].each do |step|
      streams = broadcasts { NoInternet::Hold.public_send(step, @event, by: @owner) }

      ["round:#{@round.id}:en", "rounds:#{@event.id}:pt", "pairings:#{@event.id}:es", "standings:#{@event.id}:en",
       "judge_center:#{@event.id}:en"].each { |name| assert_includes streams, name }
      assert_operator streams.count { |name| name.include?(@player.to_gid_param) }, :>=, 3, "the player's own table"
    end
  end

  test "the round page asks no more of the database with the line, held or with the module off" do
    as(@owner)
    get round_page
    with_line = queries { get round_page }
    Features.settings = Features.settings.merge(no_internet: false)
    without = queries { get round_page }

    assert_equal without.size, with_line.size
    assert_empty with_line.grep(/no_internet_(holds|updates)/)
    Features.settings = nil
    NoInternet::Hold.take(@event, by: @owner)
    held = queries { get round_page }

    assert_operator held.size, :<=, without.size + 2, "the hold and who has it"
  end

  private

  def round_page = organizer_tournament_round_path(@event, @round)

  def player_pages
    [play_me_path(@event.slug), play_event_path(@event.slug), play_pairings_path(@event.slug),
     play_standings_path(@event.slug)]
  end

  def as(user)
    reset!
    sign_in(user)
    get root_path # the flash of the sign-in
  end

  def assert_nothing_of_it
    assert_no_match(/no[-_]internet/i, response.body)
  end

  # The names of the streams something was sent on.
  def broadcasts(&block)
    names = []
    note = ->(*, payload) { names << payload[:broadcasting] }
    ActiveSupport::Notifications.subscribed(note, "broadcast.action_cable") { perform_enqueued_jobs(&block) }
    names
  end

  def queries(&block)
    list = []
    note = ->(*, payload) { list << payload[:sql] unless payload[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(note, "sql.active_record", &block)
    list
  end
end
