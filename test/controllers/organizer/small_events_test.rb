# frozen_string_literal: true

require "test_helper"

# What an organizer trying the site with a small private event ran into in the night of tests of 2026-12-25.
class SmallEventsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
  end

  test "three players with the rounds left blank play three rounds and the event ends" do
    event = start(3)

    assert_equal 3, event.swiss_rounds_count
    3.times { play_round(event) }
    assert_predicate event.reload, :finished?
  end

  test "it does not start with fewer than three, says so, and a player can still be added" do
    event = start(2)

    assert_response :unprocessable_entity
    assert_predicate event, :registration_closed?
    assert_includes css_select("main").text, "needs at least 3 players to start"
    post organizer_tournament_event_participants_path(event),
         params: { mode: "list", names: "Rui", event_participant: { accepted_terms: "1" } }
    assert_equal 3, event.event_participants.count
  end

  test "with fewer than three nothing keeps the event from being canceled" do
    event = start(2)
    to(event, "canceled")

    assert_predicate event.reload, :canceled?
  end

  test "Start pressed again leaves the clock running, and says nothing of a start" do
    event = start(4)
    press(event, "publish")
    press(event, "start")
    follow_redirect!
    began = last_round(event).started_at
    travel 20.minutes
    press(event, "start")

    assert_equal began.to_i, last_round(event).started_at.to_i
    assert_nil flash[:notice]
  end

  test "Start does nothing on a round not published yet" do
    event = start(4)
    press(event, "start")

    assert_nil last_round(event).started_at
  end

  test "a player leaves while the pairings are being checked: Publish leads to the round made again" do
    event = start(9)
    gone = last_round(event)
    Registrations::Drop.call(participant: event.event_participants.first, by: nil)
    press(event, "publish", gone)

    assert_redirected_to [:organizer, event, last_round(event).becomes(Round)]
    assert_equal I18n.t("rounds.made_again"), flash[:alert]
    assert_not last_round(event).published
  end

  test "a result corrected after the round closed draws the waiting round again" do
    event = start(16)
    2.times { play_round(event) }
    second = event.rounds.find_by(number: 2)
    pod = second.pods.order(:number).first
    result(event, pod, pod.seatings.order(:order).last.event_participant_id)
    waiting = tables(last_round(event))
    delete organizer_tournament_round_path(event, last_round(event))
    press(event, "close", second)

    assert_equal tables(last_round(event)), waiting
  end

  test "a correction without the tick shows the dialog again with its Save button" do
    event = start(8)
    play_round(event)
    press(event, "publish")
    pod = event.rounds.find_by(number: 1).pods.first
    result(event, pod, pod.seatings.last.event_participant_id)

    assert_response :unprocessable_content
    assert_select "[data-later-round-warning]"
    assert_includes css_select("[type=submit]").map { |button|
      button["value"] || button.text.squish
    }, I18n.t("results.save")
  end

  test "a result saved without choosing who won asks for it" do
    event = start(4)
    %w[publish start].each { |step| press(event, step) }
    result(event, last_round(event).pods.first, "")

    assert_response :unprocessable_content
    assert_includes response.body, I18n.t("results.pick_winner")
    assert_includes css_select("[type=submit]").map { |button|
      button["value"] || button.text.squish
    }, I18n.t("results.save")
  end

  test "the roster offers Add player before the start and, for late players, after it" do
    event = make(4)
    to(event, "registration_closed")
    get organizer_tournament_event_participants_path(event, layout: "application")

    assert_select "a[href=?]", new_organizer_tournament_event_participant_path(event)
    to(event, "swiss")
    get organizer_tournament_event_participants_path(event, layout: "application")
    assert_select "a[href=?]", new_organizer_tournament_event_participant_path(event)
  end

  test "closing registration and starting say what cannot be undone" do
    event = make(4)
    get organizer_tournament_path(event)

    assert_includes response.body, ERB::Util.h(I18n.t("organizer.shell.confirm_close_registration"))
    to(event, "registration_closed")
    get organizer_tournament_path(event)
    assert_includes response.body, ERB::Util.h(I18n.t("organizer.shell.confirm_start"))
  end

  { "an end before the start" => { end_time: "2027-02-12T02:00" },
    "a mistyped year" => { start_time: "0027-02-12T20:00" },
    "a minimum above the maximum" => { minimum_participants: "16", maximum_participants: "8" },
    "a negative maximum" => { maximum_participants: "-1" },
    "a maximum no list has" => { maximum_participants: "30000000000" },
    "a round of 9999999999 minutes" => { round_minutes: "9999999999" } }.each do |what, fields|
    test "#{what} brings the form back with what was typed" do
      assert_no_difference("Tournament.count") do
        post organizer_tournaments_path, params: { tournament: form(**fields) }
      end

      assert_response :unprocessable_entity
      assert_select "input[name='tournament[name]'][value=?]", "Noite Privada"
      assert_select ".text-danger"
      assert_no_match(/translation missing/i, response.body)
    end
  end

  test "a maximum of 0 is no limit, as a blank one" do
    assert_equal Float::INFINITY, make(4, maximum_participants: "0").maximum_participants
  end

  test "an event saved long ago with its dates the wrong way round can still change its name" do
    event = make(4)
    event.update_columns(end_time: event.start_time - 1.day) # rubocop:disable Rails/SkipsModelValidations
    patch organizer_tournament_path(event), params: { tournament: { name: "Outro nome" } }

    assert_equal "Outro nome", event.reload.name
  end

  test "the final seats the winners of the semifinals, also after a late match loss" do
    event = start(24, swiss_rounds_count: "2", top_cut_size: "10")
    2.times { play_round(event) }
    to(event, "single_elimination")
    semifinal = last_round(event)
    play_round(event, close: false)
    pod = semifinal.pods.order(:number).first
    penalise(event, pod, pod.seatings.order(:order).last.event_participant)
    press(event, "close", semifinal)

    assert_equal semifinal.results.where(type: "Advance").pluck(:event_participant_id).sort,
                 tables(last_round(event)).flatten.sort
  end

  test "a final whose winner was disqualified stays open until another winner is chosen" do
    event = start(8, swiss_rounds_count: "2", top_cut_size: "4")
    2.times { play_round(event) }
    to(event, "single_elimination")
    play_round(event, close: false)
    final = last_round(event)
    first, second = final.pods.first.seatings.order(:order).map(&:event_participant)
    penalise(event, final.pods.first, first, "disqualification")
    press(event, "close")

    assert_not_predicate event.reload, :finished?
    result(event, final.pods.first, second.id)
    press(event, "close")
    assert_equal second.id, event.event_participants.find_by(final_position: 1).id
  end

  test "a match loss in the cut leaves the swiss record as it was" do
    event = start(8, swiss_rounds_count: "2", top_cut_size: "4")
    2.times { play_round(event) }
    to(event, "single_elimination")
    play_round(event)
    pod = last_round(event).pods.first
    loser = pod.seatings.order(:order).last.event_participant
    before = EventParticipant.find(loser.id).number_of_losses
    patch reopen_organizer_tournament_path(event)
    penalise(event, pod, loser)
    press(event, "close")

    assert_equal before, EventParticipant.find(loser.id).number_of_losses
  end

  test "a fixed table given while a round waits says it starts with the next one" do
    event = start(8)
    patch fix_table_organizer_tournament_event_participant_path(event, event.event_participants.first),
          params: { fixed_table: "2" }

    assert_equal I18n.t("flash.notice.table_fixed_next", name: event.event_participants.first.name, table: 2),
                 flash[:notice]
  end

  test "a page left open that asks for a step gone by says so" do
    event = start(4)
    to(event, "registration_open")

    assert_response :unprocessable_entity
    assert_includes css_select("main").text, "cannot change from swiss to registration_open"
  end

  test "Add call refuses a table of the round before" do
    event = start(8)
    old = last_round(event).pods.first
    play_round(event)
    press(event, "publish")
    assert_no_difference("JudgeCall.count") do
      post organizer_tournament_judge_calls_path(event), params: { pod_id: old.id }
    end

    assert_equal I18n.t("flash.alert.judge_call_old_table"), flash[:alert]
    assert_difference("JudgeCall.count") do
      post organizer_tournament_judge_calls_path(event), params: { pod_id: last_round(event).pods.first.id }
    end
  end

  test "a running event with a round longer than a day, from before the limit, goes on to its end" do
    event = start(4, swiss_rounds_count: "1")
    event.update_columns(round_minutes: 9999, top_cut_round_minutes: 9999) # rubocop:disable Rails/SkipsModelValidations
    play_round(event)

    assert_predicate event.reload, :finished?
  end

  test "a match loss at a cut table counts as a game lost in the Metagame" do
    event = start(8, swiss_rounds_count: "1", top_cut_size: "4")
    play_round(event)
    to(event, "single_elimination")
    play_round(event, close: false)
    pod = last_round(event).pods.first
    loser, other = pod.seatings.order(:order).last(2).map(&:event_participant)
    penalise(event, pod, loser)
    press(event, "close")
    metagame = Metagame.new(event.reload)
    swiss = ->(player) { event.rounds.find_by(number: 1).results.find_by(event_participant: player) }

    [loser, other].each do |player|
      entry = metagame.players.find { |row| row.id == player.id }
      assert_equal swiss.call(player).is_a?(Win) ? [1, 1, 0] : [0, 2, 0], metagame.record(entry)
    end
  end

  test "canceling tells the players still in, once, in place of their registration" do
    event = make(0)
    player = users(:player_one)
    Registrations::Enroll.call(event: event, player: player.player)
    to(event, "canceled")

    assert_equal ["event_canceled"], Notification.where(user: player).pluck(:kind)
  end

  private

  def form(**fields)
    { name: "Noite Privada", state: "registration_open", game_format: "commander", start_time: "2027-02-12T20:00",
      end_time: "2027-02-13T02:00", swiss_rounds_count: "", top_cut_size: "", unlisted: "1" }.merge(fields)
  end

  def make(players, **fields)
    post organizer_tournaments_path, params: { tournament: form(**fields) }
    event = Tournament.order(:created_at).last
    names = Array.new(players) { |i| "Pessoa #{i + 1}" }.join("\n")
    if players.positive?
      post organizer_tournament_event_participants_path(event),
           params: { mode: "list", names: names, event_participant: { accepted_terms: "1" } }
    end
    event
  end

  def start(players, **)
    event = make(players, **)
    %w[registration_closed swiss].each { |state| to(event, state) }
    event.reload
  end

  def to(event, state) = patch(organizer_tournament_path(event), params: { tournament: { state: state } })
  def last_round(event) = Round.where(event_id: event.id).order(:number).last
  def tables(round) = round.pods.reload.sort_by(&:number).map { |pod| pod.seatings.map(&:event_participant_id).sort }

  def press(event, action, round = last_round(event))
    patch organizer_tournament_round_path(event, round), params: { round: { action: action } }
  end

  def result(event, pod, winner_id)
    type = pod.round.is_a?(SingleEliminationRound) ? "Advance" : "Win"
    post organizer_tournament_round_pod_results_path(event, pod.round, pod),
         params: { result: { type: type, event_participant_id: winner_id } }
  end

  # Seat 1 wins every table.
  def play_round(event, close: true)
    %w[publish start].each { |step| press(event, step) }
    last_round(event).pods.each { |pod| result(event, pod, pod.seatings.min_by(&:order).event_participant_id) }
    press(event, "close") if close
  end

  def penalise(event, pod, participant, penalty = "match_loss")
    post organizer_tournament_infractions_path(event),
         params: { infraction: { pod_id: pod.id, player_id: participant.player_id, kind: "unsporting_conduct",
                                 category: "major", penalty: penalty, description: "teste" } }
  end
end
