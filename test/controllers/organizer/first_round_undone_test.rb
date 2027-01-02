# frozen_string_literal: true

require "test_helper"
require_relative "../../support/desk_steps"

# Round 1 taken back: the tournament is as it was before the start, whoever was missing comes in, and it starts again.
class FirstRoundUndoneTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include ActionCable::TestHelper
  include DeskSteps

  setup { sign_in_desk }

  test "the tournament is before its start again, and the next start seats who was missing" do
    event = start_event(8)
    press(event, "publish")
    press(event, "start")
    get organizer_tournament_round_path(event, last_round(event))
    assert_select "form[action=?] button", organizer_tournament_round_path(event, last_round(event)),
                  text: I18n.t("rounds.undo")
    assert_includes CGI.unescapeHTML(response.body), I18n.t("rounds.undo_first_confirm")
    undo_round(event)

    assert_redirected_to organizer_tournament_event_participants_path(event, layout: "application")
    assert_equal I18n.t("flash.notice.start_taken_back"), flash[:notice]
    assert_predicate event.reload, :registration_closed?
    assert_equal [0, 0], [event.rounds.count, event.rounds_count]
    late = add_player(event, "Atrasado")
    step_to(event, "swiss")
    assert_equal [1, 9], [last_round(event).number, seated(last_round(event)).size]
    assert_includes seated(last_round(event)), late.id
  end

  test "with the results in: they go, and nobody keeps a point" do
    event = start_event(8)
    press(event, "publish")
    press(event, "start")
    report_tables(event)
    undo_round(event)

    assert_empty Result.where(event_participant_id: event.event_participants.ids)
    assert_equal [0], event.event_participants.reload.map(&:match_points).uniq
  end

  test "the rounds and the cut left blank follow the players again; the ones chosen stay" do
    blank = start_event(8)
    chosen = start_event(8, swiss_rounds_count: "4", top_cut_size: "4")
    assert_not_nil blank.swiss_rounds_count
    [blank, chosen].each { |event| undo_round(event) }

    assert_equal [nil, nil], blank.reload.values_at(:swiss_rounds_count, :top_cut_size)
    assert_equal [4, 4], chosen.reload.values_at(:swiss_rounds_count, :top_cut_size)
  end

  test "the same field is drawn the same way: undoing is no second draw" do
    event = start_event(12)
    tables = -> { last_round(event).pods.sort_by(&:number).map { |pod| pod.seatings.map(&:event_participant_id) } }
    first = tables.call
    undo_round(event)
    step_to(event, "swiss")

    assert_equal first, tables.call
  end

  test "who the start left out without check-in is in again; who the desk marked stays out" do
    event = make_event(10)
    step_to(event, "registration_closed")
    here, late, marked, back = event.event_participants.order(:created_at).to_a.then { |all| [all[0, 7], *all[7, 3]] }
    here.each { |player| patch check_in_organizer_tournament_event_participant_path(event, player) }
    patch drop_organizer_tournament_event_participant_path(event, marked), params: { reason: "no_show" }
    step_to(event, "swiss")
    assert_equal [true, "no_show"], late.reload.values_at(:dropped, :drop_reason)
    # Brought back and marked by hand during the round: the desk's own word.
    patch organizer_tournament_event_participant_path(event, back), params: { event_participant: { dropped: "false" } }
    patch drop_organizer_tournament_event_participant_path(event, back), params: { reason: "no_show" }
    undo_round(event)

    assert_equal [false, nil, nil], late.reload.values_at(:dropped, :drop_reason, :dropped_at)
    assert([marked, back].all? { |player| player.reload.dropped? })
  end

  test "a place left during the round goes to the first in line, as before any start" do
    event = start_event(8, maximum_participants: "8", minimum_participants: "4")
    waiting = event.event_participants.create!(player: users(:player_one).player, accepted_terms: true,
                                               waitlisted: true, waitlist_position: 1)
    press(event, "publish")
    patch drop_organizer_tournament_event_participant_path(event, event.event_participants.enrolled.first)
    assert_predicate waiting.reload, :waitlisted?
    undo_round(event)

    assert_predicate waiting.reload, :enrolled?
  end

  test "the public still cannot register, and the page and the players' tables say the pairings are to come" do
    event = start_event(7)
    player = event.event_participants.create!(player: users(:player_two).player, accepted_terms: true)
    undo_round(event)
    step_to(event, "swiss")
    press(event, "publish")
    user = users(:player_two)
    assert Notification.exists?(user: user, kind: "round_published")
    undo_round(event)

    assert_not Notification.exists?(user: user, kind: "round_published")
    assert_not event.reload.accepts_registrations?
    delete session_path
    sign_in_desk(user)
    [play_me_path(event.slug), play_pairings_path(event.slug), play_pairings_path(event.slug, round: 1),
     play_standings_path(event.slug), play_event_path(event.slug)].each do |path|
      get path
      assert_response :success, path
    end
    assert_predicate player.reload, :enrolled?
  end

  test "pages open on the round follow: staff, players, standings" do
    event = start_event(8)
    press(event, "publish")
    round = last_round(event)
    streams = [LiveBroadcasts.round_stream(round.id, :en), LiveBroadcasts.pairings_stream(event.id, :en),
               LiveBroadcasts.standings_stream(event.id, :en), LiveBroadcasts.rounds_stream(event.id, :en)]
    perform_enqueued_jobs
    before = streams.map { |stream| broadcasts(stream).size }
    perform_enqueued_jobs { delete organizer_tournament_round_path(event, round) }
    after = streams.map { |stream| broadcasts(stream).size }

    assert(before.zip(after).all? { |was, now| now > was }, "#{before} -> #{after}")
    get organizer_tournament_round_path(event, round)
    assert_redirected_to organizer_tournament_path(event)
    assert_equal I18n.t("rounds.taken_back"), flash[:alert]
  end

  test "pressed twice, or by two people: the second finds it done" do
    event = start_event(8)
    gone = last_round(event)
    undo_round(event)
    delete organizer_tournament_round_path(event, gone)

    assert_redirected_to organizer_tournament_path(event)
    assert_predicate event.reload, :registration_closed?
  end

  test "a 1v1 that starts in its cut goes back too" do
    event = make_event(4, game_format: "modern", swiss_rounds_count: "0", top_cut_size: "4")
    step_to(event, "registration_closed")
    step_to(event, "single_elimination")
    assert_predicate event.reload, :single_elimination?
    undo_round(event)

    assert_predicate event.reload, :registration_closed?
    step_to(event, "single_elimination")
    assert_equal 2, last_round(event).pods.count
  end

  test "round 2 first, then round 1; the log tells both" do
    event = start_event(8, swiss_rounds_count: "3")
    press(event, "publish")
    press(event, "start")
    report_tables(event)
    press(event, "close")
    assert_equal 2, last_round(event).number
    delete organizer_tournament_round_path(event, event.rounds.order(:number).first)
    assert_equal I18n.t("rounds.cannot_undo_older"), flash[:alert]
    2.times { undo_round(event) }

    assert_predicate event.reload, :registration_closed?
    assert_not event.standings_snapshots.exists?
    undone = AuditEvent.where(event: event, action: "round_undone")
    assert_equal([1, 2], undone.map { |row| row.data["round_number"] }.sort)
    step = AuditEvent.where(event: event, action: "event_state_changed").order(:created_at).last
    assert_equal %w[swiss registration_closed], step.data.values_at("from", "to")
  end

  test "a cut made smaller before the undo does not come back over the one chosen afterwards" do
    event = start_event(16, swiss_rounds_count: "2", top_cut_size: "16")
    Audit.record(:event_state_changed, subject: event, event: event, from: "swiss", to: "single_elimination",
                                       cut_was: 16)
    undo_round(event)
    patch organizer_tournament_path(event), params: { tournament: { top_cut_size: "4" } }
    step_to(event, "swiss")
    %w[publish start].each { |step| press(event, step) }
    report_tables(event)
    press(event, "close")
    undo_round(event)

    assert_equal [1, 4], [last_round(event).number, event.reload.top_cut_size]
  end

  test "canceled while the undo waited: it stays canceled, with its round" do
    event = start_event(8)
    round = last_round(event)
    Tournament.where(id: event.id).update_all(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations

    assert_not round.undo!
    assert_predicate event.reload, :canceled?
    assert Round.exists?(round.id)
  end

  test "closing the round while somebody undoes it leads to where the tournament is, not to an error" do
    event = start_event(8)
    %w[publish start].each { |step| press(event, step) }
    report_tables(event)
    controller = Organizer::RoundsController
    gone = last_round(event)
    controller.class_eval { alias_method :was_closing, :close_round }
    controller.define_method(:close_round) { |tournament| Round.find(gone.id).undo! && was_closing(tournament) }
    press(event, "close")

    assert_redirected_to organizer_tournament_path(event)
    assert_equal I18n.t("rounds.taken_back"), flash[:alert]
  ensure
    controller&.class_eval { alias_method :close_round, :was_closing }
    controller&.send(:private, :close_round)
  end

  test "who the judges wrote about in round 1 and then cancels keeps what was written" do
    event = start_event(7)
    users = users(:player_one, :player_two)
    plain, known = users.map { |user| event.event_participants.create!(player: user.player, accepted_terms: true) }
    undo_round(event)
    JudgeNotes::Add.call(event: event, participant: known, author: users(:organizer_user), body: "Chegou tarde")
    users.zip([plain, known]).each do |user, entry|
      delete session_path
      sign_in_desk(user)
      delete tournament_event_participant_path(event, entry)
    end

    assert_not EventParticipant.exists?(plain.id)
    assert_predicate known.reload, :dropped?
    assert_equal 1, known.judge_notes.count
  end

  test "a start the log says little about: who it left out is found by what it wrote with it" do
    event = make_event(10, maximum_participants: "10", minimum_participants: "4")
    waiting = event.event_participants.create!(player: users(:player_one).player, accepted_terms: true,
                                               waitlisted: true, waitlist_position: 1)
    step_to(event, "registration_closed")
    *here, late, marked = event.event_participants.enrolled.order(:created_at)
    here.each { |player| patch check_in_organizer_tournament_event_participant_path(event, player) }
    patch drop_organizer_tournament_event_participant_path(event, marked), params: { reason: "no_show" }
    event.reload.update!(maximum_participants: 9)
    waiting.reload.update!(waitlisted: true, waitlist_position: 1) if waiting.reload.enrolled?
    step_to(event, "swiss")
    AuditEvent.where(event: event, action: "event_state_changed").find_each do |row|
      row.update_columns(data: row.data.except("left_out", "worked_out")) # rubocop:disable Rails/SkipsModelValidations
    end
    undo_round(event)

    assert_equal [false, nil], late.reload.values_at(:dropped, :drop_reason)
    assert_predicate marked.reload, :dropped?
    assert_predicate waiting.reload, :waitlisted?
  end

  test "a finished or canceled tournament keeps its round 1" do
    event = start_event(8)
    event.update_columns(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
    undo_round(event)
    assert_equal 1, event.rounds.count

    event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    undo_round(event)
    assert_equal 1, event.rounds.count
  end
end
