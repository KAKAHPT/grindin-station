# frozen_string_literal: true

require "test_helper"

# The second look of the night of tests (2026-12-25): what was left when things happen late, twice or out of order.
class SmallEventsLaterTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
  end

  test "a swiss result corrected after the end puts nobody between the finalists" do
    event = finished_with_a_final
    finalists = last_round(event).seatings.map(&:event_participant_id)
    outsider = event.event_participants.where.not(id: finalists).find { |player| player.number_of_wins.zero? }
    swiss = event.rounds.where(type: "SwissRound").order(:number)
    swiss.each do |round|
      pod = round.pods.find { |table| table.seated?(outsider) }
      result(event, pod, outsider.id, confirm: "1") if pod
    end

    assert_equal [1, 2, 3, 4], event.event_participants.where(id: finalists).pluck(:final_position).sort
  end

  test "the champion disqualified after the end: the staff read that the table needs a winner" do
    event = finished_with_a_final
    pod = last_round(event).pods.sole
    champion = event.event_participants.find_by(final_position: 1)
    penalise(event, pod, champion, "disqualification")

    assert_equal I18n.t("flash.alert.table_without_winner", table: pod.number), flash[:alert]
  end

  test "a site admin's Close waits too for a final without a winner" do
    event = start(8, swiss_rounds_count: "2", top_cut_size: "4")
    2.times { play_round(event) }
    to(event, "single_elimination")
    play_round(event, close: false)
    pod = last_round(event).pods.sole
    winner = pod.seatings.min_by(&:order).event_participant
    penalise(event, pod, winner, "disqualification")

    assert_equal "not_now", Events::Control.take(event.reload, "close", by: users(:organizer_user))
    result(event, pod, pod.seatings.max_by(&:order).event_participant_id)
    assert_nil Events::Control.take(Tournament.find(event.id), "close", by: users(:organizer_user))
    assert_equal pod.seatings.max_by(&:order).event_participant_id,
                 event.event_participants.find_by(final_position: 1).id
  end

  test "a correction that draws the waiting round again says so" do
    event = start(8, swiss_rounds_count: "3")
    play_round(event)
    pod = event.rounds.find_by(number: 1).pods.order(:number).first
    result(event, pod, pod.seatings.max_by(&:order).event_participant_id)

    assert_equal I18n.t("flash.notice.result_redrawn", round: 2), flash[:notice]
  end

  test "a result or a swap sent for a round made again goes to the one there is" do
    event = start(9)
    gone = last_round(event)
    pod = gone.pods.first
    one, two = gone.seatings.first(2)
    Registrations::Drop.call(participant: event.event_participants.first, by: nil)
    page = [:organizer, event, last_round(event).becomes(Round)]
    result(event, pod, one.event_participant_id)

    assert_redirected_to page
    patch swap_organizer_tournament_round_seatings_path(event, gone),
          params: { player: one.event_participant_id, pod: one.pod_id, with_player: two.event_participant_id,
                    with_pod: two.pod_id }
    assert_redirected_to page
    assert_equal I18n.t("rounds.made_again"), flash[:alert]
  end

  test "Insert result pressed on a page of a round undone asks the page to load again" do
    event = start(8, swiss_rounds_count: "3")
    play_round(event)
    gone = last_round(event)
    delete organizer_tournament_round_path(event, gone)
    get new_organizer_tournament_round_pod_result_path(event, gone.id, SecureRandom.uuid),
        headers: { "Turbo-Frame" => "modal" }

    assert_response :success
    assert_select "turbo-frame#modal turbo-stream[action=refresh]"
  end

  test "a canceled event's round is not closed" do
    event = start(4, swiss_rounds_count: "1", top_cut_size: "0")
    play_round(event, close: false)
    to(event, "canceled")
    press(event, "close")

    assert_redirected_to [:organizer, event]
    assert_predicate event.reload, :canceled?
  end

  test "a start refused leaves the page in the state the event is still in" do
    event = start(2)

    assert_response :unprocessable_entity
    assert_includes response.body, I18n.t("organizer.shell.move_to.swiss")
    assert_predicate event, :registration_closed?
  end

  test "with three players the pages say three rounds before the start" do
    event = make(3)

    get organizer_tournament_path(event)

    assert_match(/Swiss rounds\s*3/, css_select("main").text.squish)
    get tournament_path(event.slug)
    assert_match(/3 swiss rounds/i, css_select("main").text.squish)
  end

  test "an event started with 0 rounds before the correction can be canceled" do
    event = start(4)
    event.update_columns(swiss_rounds_count: 0) # rubocop:disable Rails/SkipsModelValidations
    to(event, "canceled")

    assert_predicate event.reload, :canceled?
  end

  test "an event with limits of before still saves, and new ones that size are refused" do
    event = make(0)
    Event.where(id: event.id).update_all("participants_range = '[0,50001)'") # rubocop:disable Rails/SkipsModelValidations
    limits = { minimum_participants: "0", maximum_participants: "50000" }
    patch organizer_tournament_path(event), params: { tournament: { name: "Outro nome", **limits } }

    assert_equal "Outro nome", event.reload.name
    patch organizer_tournament_path(event), params: { tournament: { maximum_participants: "60000" } }
    assert_response :unprocessable_entity
  end

  test "numbers too large for a field and a year mistyped at the end bring the form back" do
    event = make(0)
    [{ confirmation_timeout_minutes: "99999999999" }, { check_in_opens_hours_before: "99999999999" },
     { swiss_rounds_count: "999999" }, { end_time: "20270-01-01T10:00" }].each do |fields|
      patch organizer_tournament_path(event), params: { tournament: fields }

      assert_response :unprocessable_entity, fields.inspect
    end
  end

  test "an event of the year 26 does not fill the dashboard with months" do
    old = Struct.new(:start_time).new(Time.utc(26, 3, 1))
    months = Object.new.extend(OrganizerDashboardHelper).up_next_months([old], Date.new(2026, 12, 25))

    assert_equal 13, months.size
  end

  test "a player left out at the start is not checked in afterwards, nor one added" do
    event = make(5)
    late = event.event_participants.first
    event.event_participants.where.not(id: late.id).find_each { |player| player.update!(checked_in: true) }
    %w[registration_closed swiss].each { |state| to(event, state) }
    patch check_in_organizer_tournament_event_participant_path(event, late)

    assert_predicate late.reload, :dropped?
    assert_not late.checked_in
    assert_equal I18n.t("flash.alert.not_allowed"), flash[:alert]
  end

  private

  # Four rounds' worth in two: eight players, two swiss rounds and a final of four.
  def finished_with_a_final
    event = start(8, swiss_rounds_count: "2", top_cut_size: "4")
    2.times { play_round(event) }
    to(event, "single_elimination")
    play_round(event)
    assert_predicate event.reload, :finished?
    event
  end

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

  def result(event, pod, winner_id, **)
    type = pod.round.is_a?(SingleEliminationRound) ? "Advance" : "Win"
    post organizer_tournament_round_pod_results_path(event, pod.round, pod),
         params: { result: { type: type, event_participant_id: winner_id }, ** }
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
