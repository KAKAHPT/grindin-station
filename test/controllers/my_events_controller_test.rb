# frozen_string_literal: true

require "test_helper"

class MyEventsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @mine = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    @other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = User.create!(name: "Fresh Player", email_address: "fresh@example.com", password: "password123")
    Registrations::Enroll.call(event: @mine, player: @user.player)
  end

  test "a visitor is sent to sign in and has no menu link" do
    get my_events_path
    assert_redirected_to new_session_path

    get events_path
    assert_select ".topbar-links a[href=?]", my_events_path, count: 0
  end

  test "a player sees only the events they are registered in, with a link to each" do
    sign_in
    get my_events_path
    assert_response :success
    assert_select "[data-my-rows=upcoming] [data-my-row='#{@mine.slug}'] a[href=?]", play_event_path(@mine.slug)
    assert_select "a[href=?]", play_event_path(@other.slug), count: 0
    # Owner's pick A (2026-12-14): the viewer's state over the name, Registered and Decklist missing.
    assert_select "[data-my-row='#{@mine.slug}'] .me-sts [data-my-status=registered]",
                  text: I18n.t("play.events.registered")
    assert_select "[data-my-row='#{@mine.slug}'] .me-sts [data-my-status=missing]",
                  text: I18n.t("my_events.decklist_missing")
    assert_select "[data-my-row='#{@mine.slug}'] a[data-my-add-decklist][href=?]", play_event_path(@mine.slug)
    assert_select ".topbar-links a.on[href=?]", my_events_path, text: I18n.t("topbar.my_events")
  end

  # Owner's pick A (2026-12-14): without a player limit the count read "9 9 players".
  test "an event without a player limit says the players once" do
    @mine.update_columns(participants_range: 2..) # rubocop:disable Rails/SkipsModelValidations
    sign_in
    get my_events_path
    count = @mine.event_participants.enrolled.count
    assert_select "[data-my-row='#{@mine.slug}'] .me-pl",
                  text: "#{count} #{I18n.t('my_events.players_word', count: count)}"
    assert_select "[data-my-rows] .me-rw-h", count: 0
  end

  test "a long address without a comma is cut short under the name" do
    @mine.update!(address: "Rua dos Missionarios Combonianos LOT 8 1DT")
    sign_in
    get my_events_path
    assert_select "[data-my-row='#{@mine.slug}'] .me-name small", text: "Rua dos Missionarios…"
  end

  test "the ticket shows the check-in, takes the decklist and comes back to the list" do
    @mine.update!(self_check_in_enabled: true, check_in_opens_hours_before: 1, start_time: 3.days.from_now,
                  end_time: 4.days.from_now)
    participant = @mine.event_participants.find_by!(player: @user.player)
    sign_in

    get my_events_path(view: "grid")
    assert_select "[data-my-panel] [data-my-check-in=soon]"
    assert_select "[data-my-events] [data-list-header] h1", text: I18n.t("my_events.title")
    assert_select "[data-my-events] [data-list-filter]", count: 0
    # Owner, 2026-12-14: Registered once, in amber in the ticket's foot; the panel's green word is gone.
    assert_select "[data-my-panel] [data-my-registered]", count: 0
    assert_select "[data-ticket-foot] [data-registered]", text: I18n.t("play.events.registered")
    assert_select "[data-my-panel] form[data-my-decklist-form] input[name='event_participant[decklist]']"
    patch tournament_event_participant_path(@mine, participant),
          params: { from: "my_events", event_participant: { decklist: "https://moxfield.com/decks/abc" } }
    assert_redirected_to my_events_path
    assert_equal "https://moxfield.com/decks/abc", participant.reload.decklist

    @mine.update!(check_in_opens_hours_before: 100)
    get my_events_path
    assert_select "[data-my-panel] form[data-my-check-in=open]"
    patch check_in_tournament_event_participants_path(@mine), params: { from: "my_events" }
    assert_redirected_to my_events_path
    get my_events_path
    assert_select "[data-my-panel] [data-my-checked-in]"
    assert_select "[data-user-menu-panel] a[href=?]", my_events_path
  end

  test "a player added as staff finds the event with the way into its organizer side" do
    EventStaff.create!(event: @other, user: @user, role: "scorekeeper")
    sign_in

    get my_events_path
    assert_select "[data-my-staffed] [data-staffed-event='#{@other.id}']", text: /Scorekeeper/ do
      assert_select "a[href=?]", organizer_tournament_path(@other)
    end
    get organizer_tournament_path(@other)
    assert_response :success
  end

  test "events are sorted into running now, upcoming and past" do
    running = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    running.event_participants.first.update!(player: @user.player)
    @mine.update_columns(start_time: 3.days.ago, end_time: 2.days.ago, # rubocop:disable Rails/SkipsModelValidations
                         state: Tournament.states.fetch("finished"))
    sign_in
    get my_events_path
    assert_select "[data-my-running] [data-my-live='#{running.slug}']"
    assert_select "[data-my-tabs] a", text: I18n.t("my_events.tab_past", count: 1)
    assert_select "[data-my-none]", text: /#{Regexp.escape(I18n.t('my_events.none_upcoming'))}/
    assert_select "[data-my-row]", count: 0

    get my_events_path(show: "past")
    assert_select "[data-my-rows=past] [data-my-row='#{@mine.slug}']"
  end

  # Owner, 2026-12-24: the past tickets said Registered; the place takes that spot, in the List's words.
  test "in Past, a Grid ticket shows the player's place where the state goes" do
    @mine.update_columns(start_time: 3.days.ago, end_time: 2.days.ago, # rubocop:disable Rails/SkipsModelValidations
                         state: Tournament.states.fetch("finished"))
    @mine.event_participants.find_by!(player: @user.player)
      .update_columns(final_position: 3) # rubocop:disable Rails/SkipsModelValidations
    sign_in
    get my_events_path(show: "past", view: "grid")
    assert_select "[data-upcoming-event='#{@mine.slug}'] .lp-evr-orgrow" do
      assert_select "[data-my-place]", text: /\A3rd of #{@mine.event_participants.enrolled.count}/
      assert_select "[data-registered], [data-state-line]", count: 0
    end
  end

  # Owner, 2026-12-10: a league whose dates have passed but that was never played went to Past. Only a finished
  # event is past; one whose end date has gone by without finishing sits on top with the events running now.
  test "an event past its end date but not finished stays on top, not in Past" do
    league = LeagueBuilder.build(players: 3, organizer: event_organizers(:standard_organizer),
                                 state: :registration_open, start_time: 10.days.ago, end_time: 2.days.ago)
    travel_to(5.days.ago) { Registrations::Enroll.call(event: league, player: @user.player) }
    sign_in
    get my_events_path
    assert_select "[data-my-running] [data-my-live='#{league.slug}']"
    assert_select "[data-my-live='#{league.slug}'] [data-my-not-started]", text: I18n.t("my_events.not_started")
    assert_select "[data-my-live='#{league.slug}'] .me-chip", text: I18n.t("my_events.ongoing")
    assert_select "[data-my-tabs] a", text: I18n.t("my_events.tab_past", count: 0)

    get my_events_path(show: "past")
    assert_select "[data-my-row='#{league.slug}']", count: 0
  end

  test "a running tournament's live card has no My table once the player is knocked out" do
    running = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    seat = running.event_participants.first
    seat.update!(player: @user.player)
    sign_in
    get my_events_path
    assert_select "[data-my-live='#{running.slug}'] a[href='#{play_me_path(running.slug)}']", count: 1

    round = running.rounds.create!(type: SwissRound, number: 1)
    Eliminated.create!(round: round, event_participant: seat)
    get my_events_path
    assert_select "[data-my-live='#{running.slug}'] a[href='#{play_me_path(running.slug)}']", count: 0
  end

  test "drop cancels the registration before the swiss and drops the player once it runs" do
    sign_in
    participant = @mine.event_participants.find_by!(player: @user.player)
    assert_difference -> { @mine.event_participants.count }, -1 do
      delete tournament_event_participant_path(@mine, participant)
    end

    running = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    seat = running.event_participants.first
    seat.update!(player: @user.player)
    get my_events_path
    assert_select "[data-my-live='#{running.slug}'] [data-my-drop]", count: 1
    assert_select "[data-my-decklist]", count: 0
    delete tournament_event_participant_path(running, seat)
    assert_predicate seat.reload, :dropped?
    get my_events_path
    assert_select "[data-my-dropped]"
    assert_select "[data-my-drop]", count: 0
  end

  test "a player with no events reads so and gets a link to the events" do
    @mine.event_participants.where(player: @user.player).destroy_all
    sign_in
    get my_events_path
    assert_select "[data-list-empty] a[href=?]", events_path
  end

  # Saved events (owner, 2026-12-09): a third tab beside Upcoming · Past.
  test "the Saved tab lists saved events not over and not registered, soonest first" do
    later, soon, over =
      [[9, 10], [2, 3], [-3, -2]].map do |from, to|
        event = TournamentBuilder.build(players: 0, organizer: event_organizers(:standard_organizer),
                                        state: :registration_open)
        event.update_columns(start_time: from.days.from_now, end_time: to.days.from_now) # rubocop:disable Rails/SkipsModelValidations
        event
      end
    [later, soon, over, @mine].each { |event| SavedEvent.create!(user: @user, event: event) }
    sign_in
    get my_events_path(show: "saved", view: "list")
    assert_response :success
    assert_select "[data-my-tabs] a[aria-current=true]", text: I18n.t("my_events.tab_saved", count: 2)
    rows = css_select("[data-my-rows=saved] [data-my-row]").pluck("data-my-row")
    assert_equal [soon.slug, later.slug], rows

    get my_events_path(show: "saved", view: "grid")
    assert_select "[data-save-event='#{soon.id}'] [aria-pressed=true]"
  end

  test "an empty Saved tab says how to save" do
    sign_in
    get my_events_path(show: "saved")
    assert_select "[data-my-none]", text: /#{Regexp.escape(I18n.t('my_events.none_saved'))}/
  end

  test "a player with only saved events sees the tabs" do
    other = User.create!(name: "Saver Only", email_address: "saver@example.com", password: "password123")
    SavedEvent.create!(user: other, event: @other)
    post session_path, params: { session: { email_address: other.email_address, password: "password123" } }
    get my_events_path(show: "saved")
    assert_select "[data-my-rows=saved] [data-my-row='#{@other.slug}']"
  end

  private

  # Owner, 2026-12-09: a decklist given on the league page never showed on My events (the box was for tournaments
  # only). A league ticket now has the same box, saved on the league registration, until the league ends.
  test "a league ticket shows the decklist and saves it on the league registration" do
    league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                 state: :registration_open, start_time: 2.days.from_now, end_time: 1.month.from_now)
    entry = league.event_participants.first
    entry.update_columns(player_id: @user.player.id, decklist: "https://moxfield.com/decks/league1") # rubocop:disable Rails/SkipsModelValidations
    sign_in

    get my_events_path(view: "grid")
    assert_select "[data-upcoming-event='#{league.slug}'] [data-my-panel] form[data-my-decklist-form][action=?]",
                  league_registration_path(league)
    assert_select "[data-upcoming-event='#{league.slug}'] input[name='event_participant[decklist]'][value=?]",
                  "https://moxfield.com/decks/league1"

    patch league_registration_path(league),
          params: { from: "my_events", event_participant: { decklist: "https://moxfield.com/decks/league2" } }
    assert_redirected_to my_events_path
    assert_equal "https://moxfield.com/decks/league2", entry.reload.decklist
  end

  # Owner, 2026-12-09: a league decklist is always optional (players swap decks; even the top cut does not require
  # one), so a league row never asks for it.
  test "a league without a decklist never shows Add decklist on its row" do
    league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                 state: :registration_open, start_time: 2.days.from_now, end_time: 1.month.from_now)
    league.event_participants.first.update_columns(player_id: @user.player.id) # rubocop:disable Rails/SkipsModelValidations
    sign_in

    get my_events_path
    assert_select "[data-my-row='#{league.slug}']"
    assert_select "[data-my-row='#{league.slug}'] a[data-my-add-decklist]", count: 0
  end

  # A league in play sits in the live cards on top: its decklist is one line with a + on every screen.
  test "a running league's live card has its decklist in one line that opens the box" do
    league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer))
    entry = league.event_participants.first
    entry.update_columns(player_id: @user.player.id) # rubocop:disable Rails/SkipsModelValidations
    sign_in

    get my_events_path
    assert_select "[data-my-live='#{league.slug}'] .me-deck-all [data-my-deck-summary]", text: "Decklist (optional)"
    assert_select "[data-my-live='#{league.slug}'] form[data-my-decklist-form][action=?]",
                  league_registration_path(league)

    entry.update_columns(decklist: "https://moxfield.com/decks/league1") # rubocop:disable Rails/SkipsModelValidations
    get my_events_path
    assert_select "[data-my-live='#{league.slug}'] [data-my-deck-summary]", text: /Decklist submitted/
  end

  # Owner, 2026-12-09: "Add decklist" over the deck box's own "Your deck" said the same thing twice.
  test "with the Moxfield import on the ticket's deck box has one title" do
    previous = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    sign_in
    get my_events_path(view: "grid")
    assert_select "[data-upcoming-event='#{@mine.slug}'] [data-my-decklist-form] .deck-box-label", count: 1
    assert_select "[data-upcoming-event='#{@mine.slug}'] [data-my-decklist]", count: 0
  ensure
    ENV["MOXFIELD_USER_AGENT"] = previous
  end

  def sign_in
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end
end
