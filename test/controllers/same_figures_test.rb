# frozen_string_literal: true

require "test_helper"

# An organizer had an event on their page and 0 on the organizers list. The same figure, place or
# list read on two pages has to agree: how many players an event has (EventParticipant.counted), what is past
# (Event.over) and whose event it is (Event.organized_by).
class SameFiguresTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per figure
  include Collaborators

  setup do
    @organizer = event_organizers(:standard_organizer)
    @admin = users(:organizer_user)
  end

  # Eight entries: five played to the end, one played and dropped, one never showed up, one stayed on the waiting list.
  def finished_event(**)
    event = TournamentBuilder.build(players: 8, organizer: @organizer, state: :finished)
    *played, no_show, waiting = event.event_participants.order(:created_at).to_a
    played.each.with_index(1) { |entry, place| change(entry, final_position: place, dropped: place == 6) }
    change(no_show, dropped: true)
    change(waiting, waitlisted: true, waitlist_position: 1)
    change(event, start_time: 3.days.ago, end_time: 2.days.ago, swiss_rounds_count: 3, **)
    event.reload
  end

  def change(record, **values) = record.update_columns(values) # rubocop:disable Rails/SkipsModelValidations

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def upcoming_event(name, organizer: @organizer, **values)
    event = TournamentBuilder.build(players: 0, organizer: organizer, state: :registration_open)
    change(event, name: name, start_time: 5.days.from_now, end_time: 6.days.from_now, **values)
    event.reload
  end

  def together(event, partner, state: "accepted", **)
    EventCollaboration.create!(event: event, event_organizer: partner, state: state, responded_at: Time.current, **)
  end

  def listed?(event) = css_select("[data-upcoming-event='#{event.slug}']").any?

  test "a finished tournament has the same number of players on its page, its ticket and the profile" do
    event = finished_event
    player = event.event_participants.find_by(final_position: 3).player

    get play_event_path(event.slug, locale: :en)
    assert_match(/\b6 players\b/, css_select("[data-event-header], .evhead, header").text.squish)
    get events_path(filter: "past", locale: :en, view: "list")
    assert_match(/\b6\s?registered/, css_select("[data-upcoming-event='#{event.slug}']").text)
    assert_equal 6, Profiles::History.call(user: player.user).first.participants
    assert_equal 6, event.players_count
  end

  test "before the end a dropped player and the waiting list hold no place in the count" do
    event = TournamentBuilder.build(players: 4, organizer: @organizer, state: :swiss)
    change(event.event_participants.first, dropped: true)

    assert_equal 3, Event.find(event.id).players_count
    assert_equal 3, event.players_count, "from the loaded entries"
  end

  test "who drops once the tournament is being played still counts, and is paired no more" do
    event = TournamentBuilder.build(players: 8, organizer: @organizer, state: :swiss)
    event.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.hour.ago)
    TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0 })
    Registrations::Drop.call(participant: event.event_participants.order(:created_at).first, by: @admin, reason: "drop")
    event = Event.find(event.id)

    assert_equal 8, event.players_count
    assert_equal 8, Event.preload(:event_participants).find(event.id).players_count, "from the loaded entries"
    assert_equal({ event.id => 8 }, EventParticipant.counts([event.id]))
    assert_equal 7, event.playing_participants_count, "paired, and holding a place"
    get events_path(locale: :en, view: "list")
    assert_match(/\b8\s?registered/, css_select("[data-upcoming-event='#{event.slug}']").text)
    get play_event_path(event.slug, locale: :en)
    assert_match(/\b8 players\b/, css_select("[data-event-header], .evhead, header").text.squish)
    get "/api/v1/events/#{event.slug}/info"
    assert_equal 8, response.parsed_body["players"]
    sign_in(@admin)
    get organizer_tournament_path(event, locale: :en)
    assert_match(/\A\s*8\b/, css_select("[data-overview-counters]").text)
    get organizer_tournament_event_participants_path(event, layout: "application", status: "enrolled", locale: :en)
    figures = %w[enrolled not_checked_in dropped].map { |key| css_select("#roster_count_#{key}").text }
    assert_equal %w[8 7 1], figures, "the roster: registered, still to check in, dropped"
    assert_select "tr[id^=event_participant_]:not([hidden])", 8
    get preview_organizer_tournament_path(event, locale: :en)
    assert_match(/\b8 players\b/, css_select("[data-event-header], .evhead, header").text.squish)
  end

  test "who drops while round 1 is being played is on the roster, as the figures say" do
    event = TournamentBuilder.build(players: 8, organizer: @organizer, state: :swiss)
    event.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.hour.ago)
    Registrations::Drop.call(participant: event.event_participants.order(:created_at).first, by: @admin, reason: "drop")
    sign_in(@admin)

    { "enrolled" => 8, "dropped" => 1, nil => 8 }.each do |status, count|
      get organizer_tournament_event_participants_path(event, layout: "application", status: status, locale: :en)
      assert_select "tr[id^=event_participant_]:not([hidden])", count, status.to_s
      assert_select "#roster_count_#{status}", count.to_s if status
    end
  end

  test "a league of the older pickup mode counts the same on its page and its ticket when somebody leaves" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer)
    change(league, play_mode: :pickup)
    pod = league.rounds.create!(type: SwissRound, number: 1).pods.first!
    change(pod.seatings.first!.event_participant, dropped: true)
    league = League.find(league.id)

    assert_equal league.event_participants.count(&:counted?), EventParticipant.counts([league.id])[league.id]
    assert_equal 3, league.players_count
  end

  test "the organizer's cards and the admin pages count the same players" do
    event = finished_event
    sign_in(@admin)

    get organizer_tournaments_path(past: 1, locale: :en)
    assert_match(/\b6 registered/, css_select("##{ActionView::RecordIdentifier.dom_id(event, :card)}").text)
    @admin.update!(admin: true)
    get admin_events_path(locale: :en)
    assert_match(/\b6\b/, css_select("tr[data-event='#{event.id}'] td.r").first.text)
    get admin_event_path(event)
    assert_response :success
  end

  test "the profile leaves out the events the player only waited for or did not show up to" do
    event = finished_event
    entries = event.event_participants.order(:created_at).to_a

    assert_equal 1, Profiles::History.call(user: entries[5].player.user).size, "played, then dropped"
    assert_empty Profiles::History.call(user: entries[6].player.user)
    assert_empty Profiles::History.call(user: entries[7].player.user)
  end

  test "a tournament that runs past its end is not past on the organizer page, the circuit or the API" do
    event = TournamentBuilder.build(players: 4, organizer: @organizer, state: :swiss)
    change(event, start_time: 10.hours.ago, end_time: 1.hour.ago, circuit_id: circuits(:standard_circuit).id)

    assert_includes Event.not_over, event
    assert_not_predicate event.reload, :over?
    get circuit_path(circuits(:standard_circuit), locale: :en)
    assert_select "[data-coming-event=?]", event.slug
    get "/api/v1/organizers/#{@organizer.user.handle}/events"
    assert_includes response.parsed_body["events"].pluck("slug"), event.slug
  end

  test "a league waiting for its cut after its end date is still on now, everywhere" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :closed, start_time: 1.month.ago,
                                 end_time: 1.day.ago)

    get events_path(locale: :en)
    assert listed?(league)
    get events_path(filter: "past", locale: :en)
    assert_not listed?(league)
    assert_includes League.ongoing, league
    get "/api/v1/organizers/#{@organizer.user.handle}/events"
    assert_includes response.parsed_body["events"].pluck("slug"), league.slug
  end

  test "an event whose date is to be announced never goes to Past by its estimate" do
    event = upcoming_event("Some Day", start_time: 3.days.ago, end_time: 2.days.ago, date_tba: true)

    get events_path(locale: :en)
    assert listed?(event)
    get events_path(filter: "past", locale: :en)
    assert_not listed?(event)
  end

  test "Event.over and Event#over? agree" do
    [finished_event, upcoming_event("Soon"), upcoming_event("Late", start_time: 3.days.ago, end_time: 1.day.ago),
     TournamentBuilder.build(players: 0, organizer: @organizer, state: :single_elimination)].each do |event|
      assert_equal event.over?, Event.over.exists?(event.id), event.name
      assert_equal event.over?, !Event.not_over.exists?(event.id), event.name
    end
  end

  test "the /events organizer filter, its choices and the API have the events organized together" do
    partner = other_organizer
    shared = upcoming_event("Shared Cup")
    asked = upcoming_event("Asked Cup")
    together(shared, partner)
    together(asked, partner, state: "pending")

    get events_path(organizer: partner.user.handle, locale: :en)
    assert_select "select[name=organizer] option[value=?]", partner.user.handle
    assert listed?(shared)
    assert_not listed?(asked)
    get "/api/v1/organizers/#{partner.user.handle}/events"
    assert_equal [shared.slug], response.parsed_body["events"].pluck("slug")
  end

  test "an organizer's Road figures count the qualifiers organized together" do
    partner = other_organizer
    event = upcoming_event("Qualifier", road_ticket_count: 2)
    together(event, partner)

    assert_equal 2, Road::Board.organizer_figures(partner)[:tickets]
  end

  test "the admin sees the events organized together, so that organizer is not without events" do
    partner = other_organizer
    together(upcoming_event("Shared Cup"), partner)
    @admin.update!(admin: true)
    sign_in(@admin)

    get admin_organizers_path(locale: :en)
    assert_select "[data-organizer='#{partner.id}'] [data-together]", text: "+ 1 together"
    assert_select "[data-organizer='#{partner.id}'] summary small.ol-narrow", text: "+ 1 together"
    get admin_organizers_path(show: "no_events")
    assert_select "[data-organizer='#{partner.id}']", 0
  end

  test "the Staff page says organizer access only while the organization has it" do
    partner = other_organizer
    event = upcoming_event("Shared Cup")
    collab = together(event, partner, give_access: true, invited_by_id: @admin.id)
    access = /#{I18n.t('organizer.collaborations.with_access')}/
    sign_in(@admin)

    get organizer_tournament_staff_index_path(event, locale: :en)
    assert_select "[data-collab-row='#{collab.id}']", text: access, count: 0
    event.event_staff.create!(user: partner.user, role: "organizer")
    get organizer_tournament_staff_index_path(event, locale: :en)
    assert_select "[data-collab-row='#{collab.id}']", text: access
  end

  test "a Staff organizer cancels the request they see, and the circuits they pick from carry their owner's name" do
    partner = other_organizer
    event = upcoming_event("Shared Cup")
    event.event_staff.create!(user: partner.user, role: "organizer")
    open = Circuit.create!(name: "Open Season", event_organizer: other_organizer(name: "Outra"), accepts_requests: true)
    request = CircuitRequest.create!(event: event, circuit: open, requested_by: partner.user)
    sign_in(partner.user)

    get edit_organizer_tournament_path(event, locale: :en)
    assert_select "optgroup[label=?]", "Circuits by #{@organizer.name}"
    delete organizer_circuit_request_path(request)
    assert_not CircuitRequest.pending.exists?(request.id)
  end

  test "someone who does not organize the event cannot cancel its request" do
    event = upcoming_event("Shared Cup")
    open = Circuit.create!(name: "Open Season", event_organizer: other_organizer, accepts_requests: true)
    request = CircuitRequest.create!(event: event, circuit: open, requested_by: @admin)
    stranger = other_organizer
    event.event_staff.create!(user: stranger.user, role: "judge")
    sign_in(stranger.user)

    delete organizer_circuit_request_path(request)
    assert_response :not_found
    assert CircuitRequest.pending.exists?(request.id)
  end

  test "in a finished league the viewer's own line shows the place of the standings" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :finished, start_time: 2.days.ago,
                                 end_time: 1.day.ago)
    entries = league.event_participants.order(:created_at).to_a
    entries.each.with_index { |entry, i| change(entry, league_score: 1000 - (i * 100), final_position: 4 - i) }
    champion = entries.last.player.user
    champion.update!(password: "password123")
    sign_in(champion)

    get league_path(league.slug, locale: :en)
    assert_select "[data-viewer-rank]", text: "#1"
  end

  test "the league's staff find Manage on its public page" do
    league = LeagueBuilder.build(players: 0, organizer: @organizer)
    get league_path(league.slug)
    assert_select "[data-manage-event]", count: 0
    sign_in(@admin)
    get league_path(league.slug, locale: :en)
    assert_select "[data-manage-event][href*=?]", organizer_league_path(league)
  end

  test "the organizer's league page tells the time of the public page" do
    league = LeagueBuilder.build(players: 0, organizer: @organizer)
    sign_in(@admin)

    get organizer_league_path(league, tab: "details", locale: :en)
    assert_select "time", text: I18n.l(league.start_time, format: I18n.t("play.events.time_format"))
  end

  test "a canceled event counts in no figure of its circuit" do
    circuit = Circuit.create!(name: "Season", event_organizer: @organizer)
    finished_event(circuit_id: circuit.id)
    upcoming_event("Off", circuit_id: circuit.id, state: Tournament.states.fetch("canceled"))
    sign_in(@admin)

    get organizer_circuit_path(circuit, locale: :en)
    assert_select ".co-stats dd", text: "1"
    assert_select ".co-stats dd", text: I18n.t("organizer.circuits.page.stats.of", done: 1, total: 1, locale: :en)
    assert_select "[data-circuit-event]", 2
  end
end
