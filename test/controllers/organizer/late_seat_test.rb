# frozen_string_literal: true

require "test_helper"
require_relative "../../support/desk_steps"

# Round 1 is being played and somebody was missing: they take the free seat of a table of three and play it. Nobody
# else moves.
class LateSeatTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper
  include DeskSteps

  setup { sign_in_desk }

  test "added straight to a table of three: the fourth seat, and nobody else moves" do
    event = playing(11)
    table = three(event)
    before = seats(event)
    late = add_player(event, "Atrasado", pod_id: table.id)

    assert_equal I18n.t("flash.notice.late_player_seated", name: "Atrasado", table: table.number), flash[:notice]
    seat = Seating.find_by!(event_participant: late)
    assert_equal [table.id, 4, "manual", nil], [seat.pod_id, seat.order, seat.assigned_by, seat.cost]
    assert_equal before, seats(event).except(late.id)
    assert_equal 4, table.reload.size
    assert_empty Tournaments::LateSeat.tables(event.reload)
  end

  test "they play the round: a win is a win, and round 2 pairs them like anyone" do
    event = playing(7)
    late = add_player(event, "Atrasado", pod_id: three(event).id)
    report_tables(event, last_round(event).pods.reject { |pod| pod.seated?(late) })
    table = Pod.joins(:seatings).find_by(seatings: { event_participant_id: late.id })
    post organizer_tournament_round_pod_results_path(event, table.round, table),
         params: { result: { type: "Win", event_participant_id: late.id } }
    press(event, "close")

    player = EventParticipant.find(late.id)
    assert_equal [event.points_win, 1, 0, 0],
                 [player.match_points, player.number_of_wins, player.short_count, player.seat_counts[1]]
    assert_equal 1, player.seat_counts[4]
    assert_includes seated(last_round(event)), late.id
    assert_equal 2, last_round(event).number
  end

  test "the dialog asks only while there is such a table, and starts in round 2 unless told" do
    event = playing(11)
    table = three(event)
    get new_organizer_tournament_event_participant_path(event)
    assert_select "select[name=pod_id] option", 2
    assert_select "select[name=pod_id] option[selected]", 0
    assert_select "select[name=pod_id] option[value='#{table.id}']",
                  I18n.t("organizer.roster.add.at_table", table: table.number)
    late = add_player(event, "Sem mesa", pod_id: "")
    assert_equal I18n.t("flash.notice.late_player_added", round: 2), flash[:notice]
    assert_not Seating.exists?(event_participant: late)

    full = playing(8)
    get new_organizer_tournament_event_participant_path(full)
    assert_select "select[name=pod_id]", 0
  end

  test "whoever is in and has no table is seated from the roster's menu" do
    event = playing(11)
    table = three(event)
    late = add_player(event, "Sem mesa")
    get organizer_tournament_event_participants_path(event, layout: "application")
    assert_select "form[action=?]", seat_organizer_tournament_event_participant_path(event, late), 1
    assert_select "[data-row-act=seat]", 1
    patch seat_organizer_tournament_event_participant_path(event, late), params: { pod_id: table.id }

    assert_equal I18n.t("flash.notice.late_player_seated", name: "Sem mesa", table: table.number), flash[:notice]
    assert_includes table.seatings.pluck(:event_participant_id), late.id
    get organizer_tournament_event_participants_path(event, layout: "application")
    assert_select "[data-row-act=seat]", 0
  end

  test "left out by the start and brought back: seated the same way" do
    event = make_event(12)
    step_to(event, "registration_closed")
    *here, gone = event.event_participants.order(:created_at).to_a
    here.each { |player| patch check_in_organizer_tournament_event_participant_path(event, player) }
    step_to(event, "swiss")
    press(event, "publish")
    patch organizer_tournament_event_participant_path(event, gone), params: { event_participant: { dropped: "false" } }
    patch seat_organizer_tournament_event_participant_path(event, gone), params: { pod_id: three(event).id }

    assert_includes seated(last_round(event)), gone.id
  end

  test "not at a table that reported, has a penalty, or is full; not twice; not with the round closed" do
    event = playing(10) # tables of 4, 3 and 3
    first, second = last_round(event).pods.order(:number).select { |pod| pod.seatings.size == 3 }
    report_tables(event, [first])
    late = add_player(event, "Atrasado", pod_id: first.id)
    assert_equal I18n.t("flash.notice.late_player_not_seated", round: 2), flash[:notice]
    assert_predicate late, :enrolled?
    assert_not_includes seated(last_round(event)), late.id

    second.update!(pending_result: { "type" => "Draw" })
    refused(event, late, second)
    second.update!(pending_result: nil)
    full = last_round(event).pods.find { |pod| pod.seatings.size == 4 }
    refused(event, late, full)
    patch seat_organizer_tournament_event_participant_path(event, late), params: { pod_id: second.id }
    assert_includes seated(last_round(event)), late.id
    refused(event, late, second)
  end

  test "only in round 1, only one who is in and sits nowhere" do
    event = playing(11, swiss_rounds_count: "3")
    table = three(event)
    seated_player = last_round(event).pods.where.not(id: table.id).first.event_participants.first
    refused(event, seated_player, table)
    waiting = event.event_participants.create!(player: users(:player_one).player, accepted_terms: true,
                                               waitlisted: true, waitlist_position: 1)
    refused(event, waiting, table)
    report_tables(event)
    press(event, "close")
    press(event, "publish")
    event.reload
    assert_empty Tournaments::LateSeat.tables(event)
    refused(event, event.event_participants.enrolled.first, three(event))
  end

  test "a table of another event, or of nobody, seats no one" do
    event = playing(11)
    other = playing(11)
    late = add_player(event, "Atrasado", pod_id: three(other).id)
    assert([event, other].none? { |one| seated(last_round(one)).include?(late.id) })
    refused(event, late, three(other))
  end

  test "the player hears their table, the three see them, and the log tells who did it" do
    event = playing(11)
    table = three(event)
    late = event.event_participants.create!(player: users(:player_two).player, accepted_terms: true)
    clear_enqueued_jobs
    patch seat_organizer_tournament_event_participant_path(event, late), params: { pod_id: table.id }

    assert_equal table.round, Notification.find_by!(user: users(:player_two), kind: "round_published").subject
    assert_enqueued_with(job: Live::BroadcastRoundJob, args: [table.round.becomes(SwissRound), { tables: true }])
    row = AuditEvent.where(event: event, action: "late_player_seated").sole
    assert_equal [users(:organizer_user).id, late.id, table.number],
                 [row.actor_user_id, row.data["participant_id"], row.data["table"]]
    delete session_path
    sign_in_desk(users(:player_two))
    get play_me_path(event.slug)
    assert_select "[data-table-number]", table.number.to_s
  end

  test "seated where check-in is used: here, so a start made again does not leave them out" do
    event = make_event(11)
    step_to(event, "registration_closed")
    patch check_in_all_organizer_tournament_event_participants_path(event)
    step_to(event, "swiss")
    press(event, "publish")
    late = add_player(event, "Atrasado", pod_id: three(event).id)
    undo_round(event)
    step_to(event, "swiss")
    assert_equal [true, 12], [late.reload.enrolled?, seated(last_round(event)).size]

    unused = playing(11)
    assert_not add_player(unused, "Outro", pod_id: three(unused).id).checked_in?
  end

  test "the choice of table is still there after a list of names is refused" do
    event = playing(11)
    post organizer_tournament_event_participants_path(event),
         params: { mode: "list", names: "", event_participant: { accepted_terms: "1" } }

    assert_response :unprocessable_entity
    assert_select "select[name=pod_id]", 1
  end

  test "disqualified from the roster: the tournament is held before the table is looked for" do
    event = playing(11)
    late = add_player(event, "Atrasado", pod_id: three(event).id)
    asked = []
    looked = /FOR NO KEY UPDATE|FROM "pods" INNER JOIN/
    watch = ->(*, payload) { asked << payload[:sql] if payload[:sql].match?(looked) }
    ActiveSupport::Notifications.subscribed(watch, "sql.active_record") do
      Infraction.create!(event: event, player: late.player, kind: "unsporting_conduct", category: "cheating",
                         penalty: "disqualification", description: "teste")
    end

    assert_match(/FOR NO KEY UPDATE/, asked.first)
    assert three(event).nil? && last_round(event).pods.find { |pod| pod.seated?(late) }.penalised?(late)
  end

  test "a 1v1 has no such seat; a caster or a scorekeeper does not seat" do
    event = start_event(5, game_format: "modern", swiss_rounds_count: "3", top_cut_size: "0")
    press(event, "publish")
    assert_empty Tournaments::LateSeat.tables(event.reload)

    event = playing(11)
    late = add_player(event, "Atrasado")
    EventStaff.create!(event: event, user: users(:player_one), role: "scorekeeper")
    delete session_path
    sign_in_desk(users(:player_one))
    patch seat_organizer_tournament_event_participant_path(event, late), params: { pod_id: three(event).id }
    assert_not_includes seated(last_round(event)), late.id
  end

  private

  def playing(players, **)
    event = start_event(players, **)
    %w[publish start].each { |step| press(event, step) }
    event.reload
  end

  def three(event) = last_round(event).pods.order(:number).find { |pod| pod.seatings.count == 3 }

  def seats(event)
    Seating.joins(:pod).where(pods: { round_id: last_round(event).id })
      .to_h { |seat| [seat.event_participant_id, [seat.pod_id, seat.order]] }
  end

  def refused(event, player, pod)
    before = seats(event)
    patch seat_organizer_tournament_event_participant_path(event, player), params: { pod_id: pod.id }
    assert_equal I18n.t("flash.alert.late_seat_taken"), flash[:alert]
    assert_equal before, seats(event)
  end
end
