# frozen_string_literal: true

require "test_helper"

# The owner's decisions of 2026-12-25: a late player plays from the next round, a disqualified one leaves, and a player
# added by e-mail is told.
class LateAndDisqualifiedTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include ActionMailer::TestHelper

  setup do
    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
  end

  test "a player who arrives during round 1 plays round 2, with no points for the one missed" do
    event = start(8, swiss_rounds_count: "3")
    %w[publish start].each { |step| press(event, step) }
    get organizer_tournament_event_participants_path(event, layout: "application")
    assert_select "a[href=?]", new_organizer_tournament_event_participant_path(event)
    late = add(event, "Atrasado")

    assert_equal I18n.t("flash.notice.late_player_added", round: 2), flash[:notice]
    assert_not_includes seated(last_round(event)), late.id
    last_round(event).pods.each { |pod| result(event, pod, pod.seatings.first.event_participant_id) }
    press(event, "close")
    assert_includes seated(last_round(event)), late.id
    assert_equal [0, 0, 0, 0], [late.match_points, late.number_of_wins, late.number_of_losses, late.number_of_draws]
  end

  test "one added while round 2 waits is in its pairings, drawn again" do
    event = start(8, swiss_rounds_count: "3")
    play_round(event)
    waiting = last_round(event)
    late = add(event, "Atrasado")

    assert_not Round.exists?(waiting.id)
    assert_includes seated(last_round(event)), late.id
    assert_equal 2, last_round(event).number
  end

  test "once round 2 is out nobody else comes in" do
    event = start(8, swiss_rounds_count: "3")
    play_round(event)
    press(event, "publish")

    assert_no_difference("EventParticipant.count") { post_name(event, "Tarde de mais") }
    assert_equal I18n.t("flash.alert.registration_closed"), flash[:alert]
    get organizer_tournament_event_participants_path(event, layout: "application")
    assert_select "a[href=?]", new_organizer_tournament_event_participant_path(event), count: 0
  end

  test "an event of one round takes nobody once it is out" do
    event = start(4, swiss_rounds_count: "1", top_cut_size: "0")
    press(event, "publish")

    assert_not event.reload.takes_late_players?
  end

  test "somebody on the waiting list may be the late player" do
    event = start(8, swiss_rounds_count: "3")
    waiting = event.event_participants.create!(player: users(:player_one).player, accepted_terms: true,
                                               waitlisted: true, waitlist_position: 1)
    press(event, "publish")
    patch promote_organizer_tournament_event_participant_path(event, waiting)

    assert_predicate waiting.reload, :enrolled?
    assert_equal I18n.t("flash.notice.late_player_added", round: 2), flash[:notice]
  end

  test "a disqualified player leaves the tournament, and returns when it is taken back" do
    event = start(8, swiss_rounds_count: "3")
    play_round(event, close: false)
    pod = last_round(event).pods.first
    out = pod.seatings.last.event_participant
    penalise(event, pod, out, "disqualification")

    assert_equal I18n.t("flash.notice.player_disqualified", name: out.name), flash[:notice]
    assert_equal [true, "disqualified"], [out.reload.dropped?, out.drop_reason]
    press(event, "close")
    assert_not_includes seated(last_round(event)), out.id
    delete organizer_tournament_event_participant_infraction_path(event, out, Infraction.find_by!(player: out.player))
    assert_not out.reload.dropped?
    assert_includes seated(last_round(event)), out.id
  end

  test "a disqualification with no table takes the player out too, and one who had left stays out when it goes" do
    event = start(8, swiss_rounds_count: "3")
    first, second = event.event_participants.first(2)
    Registrations::Drop.call(participant: second, by: nil)
    [first, second].each { |player| disqualify(event, player) }

    assert_predicate first.reload, :dropped?
    Infraction.where(event: event).find_each(&:destroy!)
    assert_not first.reload.dropped?
    assert_equal "drop", second.reload.drop_reason
  end

  test "disqualified after the end: placed after everybody who stayed" do
    event = start(8, swiss_rounds_count: "1", top_cut_size: "0")
    play_round(event)
    champion = event.event_participants.find_by!(final_position: 1)
    disqualify(event, champion)

    assert_equal 8, champion.reload.final_position
  end

  test "a player added by e-mail gets one, which says how to enter an account made now" do
    event = make(0)
    known = users(:player_two)
    { known.email_address => false, "nova.pessoa@example.com" => true }.each do |email, fresh|
      perform_enqueued_jobs do
        assert_emails(1) do
          post organizer_tournament_event_participants_path(event),
               params: { mode: "email",
                         event_participant: { player_email: email, player_name: "Nova", accepted_terms: "1" } }
        end
      end
      mail = ActionMailer::Base.deliveries.last

      assert_equal [email], mail.to
      assert_match event.name, mail.subject
      words = I18n.t("invitations_mailer.added.#{fresh ? 'new_account' : 'never_in'}")
      [mail.text_part, mail.html_part].each do |part|
        assert_includes part.body.to_s, words
        assert_includes part.body.to_s, "/passwords/new"
      end
    end
    assert_no_emails { perform_enqueued_jobs { post_name(event, "Sem e-mail") } }
  end

  test "added to a draft: told once it opens, never twice" do
    event = make(0, state: "draft")
    add_by_mail =
      lambda do |email|
        post organizer_tournament_event_participants_path(event),
             params: { mode: "email",
                       event_participant: { player_email: email, player_name: "Nova", accepted_terms: "1" } }
      end
    assert_no_emails { perform_enqueued_jobs { add_by_mail.call("nova.pessoa@example.com") } }
    assert_emails(1) { perform_enqueued_jobs { to(event, "registration_open") } }
    assert_no_emails { perform_enqueued_jobs { to(event, "registration_closed") } }
  end

  test "a late player's table page says they play from the next round, not that they have a bye" do
    event = start(8, swiss_rounds_count: "3")
    press(event, "publish")
    late = event.event_participants.create!(player: users(:player_two).player, accepted_terms: true)
    delete session_path
    post session_path, params: { session: { email_address: users(:player_two).email_address, password: "password123" } }
    get play_me_path(event.slug)

    assert_includes response.body, I18n.t("play.tables.next_round")
    assert_not_includes response.body, I18n.t("play.tables.bye")
    Advance.create!(round: last_round(event), event_participant: late)
    get play_me_path(event.slug)
    assert_includes response.body, I18n.t("play.tables.bye")
  end

  test "the champion disqualified after the end, from the roster: last, and the feed names the new one" do
    event = final_being_played
    pod = last_round(event).pods.first
    result(event, pod, pod.seatings.first.event_participant_id)
    press(event, "close")
    event.update_columns(unlisted: false) # rubocop:disable Rails/SkipsModelValidations
    Tournaments::FinishTournamentJob.perform_now(event.reload)
    disqualify(event, event.event_participants.find_by!(final_position: 1).tap { |old| @old = old })

    assert_equal 8, @old.reload.final_position
    champion = event.event_participants.find_by!(final_position: 1)
    assert_includes pod.seatings.pluck(:event_participant_id), champion.id
    assert_includes Post.where(event: event).sole.body, champion.name
  end

  test "disqualified from the roster at the final's table, with the win in: the table needs another winner" do
    event = final_being_played
    pod = last_round(event).pods.first
    out, other = pod.seatings.first(2).map(&:event_participant)
    result(event, pod, out.id)
    disqualify(event, out)
    press(event, "close")
    assert_not event.reload.finished?

    result(event, pod, other.id)
    press(event, "close")
    assert_equal([1, 8], [other, out].map { |player| player.reload.final_position })
  end

  test "Time called never lets a disqualified player through" do
    event = final_being_played(top_cut_timeout_rule: "highest_seed_advances")
    pod = last_round(event).pods.first
    out = pod.seatings.min_by(&:order).event_participant
    penalise(event, pod, out, "disqualification")
    post timeout_organizer_tournament_round_pod_results_path(event, last_round(event), pod)
    press(event, "close")

    assert_predicate event.reload, :finished?
    assert_equal 8, out.reload.final_position
  end

  test "disqualified while the next cut round waits: no seat in it, and the seat again when taken back" do
    event = start(16, swiss_rounds_count: "1", top_cut_size: "16")
    play_round(event)
    to(event, "single_elimination")
    play_round(event)
    out = last_round(event).pods.first.seatings.first.event_participant
    disqualify(event, out)
    assert_equal [2, 3], [last_round(event).number - 1, seated(last_round(event)).size]
    assert_not_includes seated(last_round(event)), out.id

    Infraction.find_by!(player: out.player).destroy!
    assert_includes seated(last_round(event)), out.id
  end

  test "the start of an event of one round promises no late player" do
    { "1" => "confirm_start_last", "3" => "confirm_start" }.each do |rounds, key|
      event = make(4, swiss_rounds_count: rounds, top_cut_size: "0")
      to(event, "registration_closed")
      get organizer_tournament_path(event)
      assert_includes CGI.unescapeHTML(response.body), I18n.t("organizer.shell.#{key}")
    end
  end

  test "emergency mode names a player the computer does not have" do
    event = start(8, swiss_rounds_count: "3")
    press(event, "publish")
    computer = NoInternet::Fingerprint.data(Tournament.find(event.id))
    add(event, "Atrasado")
    site = NoInternet::Fingerprint.data(Tournament.find(event.id))
    found = NoInternet::Compare.new(event.reload, site: site, computer: computer).all

    assert_equal([%w[Atrasado playing absent]], found.map { |row| row.values_at("player", "site", "computer") })
  end

  private

  # A top 4 being played by 8 players.
  def final_being_played(**)
    event = start(8, swiss_rounds_count: "1", top_cut_size: "4", **)
    play_round(event)
    to(event, "single_elimination")
    %w[publish start].each { |step| press(event, step) }
    event.reload
  end

  def seated(round) = round.pods.reload.flat_map { |pod| pod.seatings.map(&:event_participant_id) }

  def post_name(event, name)
    post organizer_tournament_event_participants_path(event),
         params: { mode: "manual", event_participant: { player_name: name, accepted_terms: "1" } }
  end

  def add(event, name)
    post_name(event, name)
    event.event_participants.order(:created_at).last
  end

  def disqualify(event, participant)
    Infraction.create!(event: event, player: participant.player, kind: "unsporting_conduct", category: "cheating",
                       penalty: "disqualification", description: "teste")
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
