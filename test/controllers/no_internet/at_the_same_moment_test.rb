# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# A computer takes the event, or brings back what was played without internet, at the very moment somebody presses a
# button on the site. One of them waits, and then finds the event as it is now: nothing happens twice or half, and
# nobody gets an error. Real requests on real connections, so no wrapping transaction; the test removes what it made.
class NoInternetAtTheSameMomentTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include NoInternetEvent

  self.use_transactional_tests = false

  setup do
    @started = Time.current
    @players = Player.pluck(:id)
    @owner = users(:organizer_user)
    @staff = signed_in
  end

  teardown do
    Tournament.where(created_at: @started..).find_each(&:destroy!)
    users = Player.where.not(id: @players).filter_map(&:user)
    Player.where.not(id: @players).find_each(&:destroy!)
    users.each(&:destroy!)
    [Notification, AuditEvent, Session].each { |model| model.where(created_at: @started..).delete_all }
  end

  # One test for each kind of moment: every one of them loads the fixtures again.
  test "taken by a computer while somebody closes a round, undoes one or makes the cut: not done, and they are told" do
    start
    play(@round)
    refused_behind_a_computer { close(@round) }
    assert_not_predicate @round.reload, :past?

    start
    second = second_round
    refused_behind_a_computer { undo(second) }
    assert_equal [1, 2], numbers

    start(rounds: 1)
    play(@round)
    close(@round)
    refused_behind_a_computer { cut }
    assert_equal ["swiss", [1]], [@event.reload.state, numbers]

    start
    play(@round)
    one_behind_the_other(-> { close(@round) }, -> { take })
    assert_equal [true, true, [1, 2]], [@round.reload.past?, @event.reload.no_internet_held?, numbers], "closed first"
  end

  test "the update being written while somebody closes or undoes a round: whole, or not at all" do
    start
    update, body = ready_update { play(@round) }
    one_behind_the_other(-> { update.work }, -> { close(@round) })
    assert_brought(update, body)
    assert_equal organizer_tournament_round_url(@event, @round), @staff.response.location, "it was closed already"

    start
    update, body = ready_update { @second = second_round }
    one_behind_the_other(-> { update.work }, -> { undo(@second) })
    assert_brought(update, body)
    assert_equal I18n.t("rounds.cannot_undo_older"), @staff.flash[:alert]

    start
    update, = ready_update { @second = second_round }
    one_behind_the_other(-> { undo(@second) }, -> { update.work })
    assert_equal ["changed", [1]], [update.reload.state, numbers], "undone first: both are shown"
    assert_equal I18n.t("flash.notice.round_rollback"), @staff.flash[:notice]
  end

  # Nobody holds the event: the list came from a file. From the answer to the end of the writing it is held.
  test "a result pressed while the update is written, nobody holding the event: refused, and all of it is there" do
    start
    update, body = ready_update(held: true) { nil }
    pod = @round.pods.order(:number).first
    held(Round, @round.id) do
      [-> { update.work }, -> { report(pod, pod.event_participants.last) }].each_with_object([]) do |act, all|
        settle(all << request(&act))
      end
    end

    assert_equal I18n.t("no_internet.held.staff"), @staff.flash[:alert]
    assert_brought(update, body)
    assert_not_predicate @event.reload, :no_internet_held?
  end

  # The penalty has its table and waits for the round; the update has the event and waits for the table. The penalty
  # then writes its line of the audit, which points at the event: it may not wait for the update there.
  test "a match loss taken back while the update begins: neither blocks the other" do
    start
    penalty = nil
    update, = ready_update { penalty = penalised_seat }
    faults = []
    listener = ->(*, payload) { faults << payload[:exception].first if payload[:exception] }
    ActiveSupport::Notifications.subscribed(listener, "sql.active_record") do
      held(Round, @round.id) do
        [-> { remove(penalty) }, -> { update.work }].each_with_object([]) { |act, all| settle(all << request(&act)) }
      end
    end

    assert_empty faults.grep(/Deadlock/), "one of them had to begin again"
    assert_equal I18n.t("organizer.infractions.removed"), @staff.flash[:notice]
    assert_equal "changed", update.reload.state
    assert_empty Penalty.current.where(round: @round)
    assert_equal 8, Result.current.where(round: @round).count
  end

  private

  def start(**)
    @event = running_event(**)
    @round = @event.rounds.first
  end

  def refused_behind_a_computer(&step)
    before = fingerprint(@event)
    one_behind_the_other(-> { take }, step)

    assert_equal [302, I18n.t("no_internet.held.staff")], [@staff.response.status, @staff.flash[:alert]]
    assert_predicate @event.reload, :no_internet_held?
    assert_equal before, fingerprint(@event)
  end

  def assert_brought(update, body)
    assert_equal "done", update.reload.state
    assert_equal body["log"]["end"], fingerprint(@event)
    assert_equal [*1..numbers.size], numbers
  end

  def numbers = Round.where(event_id: @event.id).order(:number).pluck(:number)

  def signed_in
    ActionDispatch::Integration::Session.new(Rails.application).tap do |staff|
      staff.post session_path, params: { session: { email_address: @owner.email_address, password: "password123" } }
    end
  end

  def take = NoInternet::Hold.take(Tournament.find(@event.id), by: @owner, laptop: SecureRandom.uuid)

  def close(round)
    @staff.patch organizer_tournament_round_path(@event, round), params: { round: { action: "close" } }
  end

  def cut = @staff.patch(organizer_tournament_path(@event), params: { tournament: { state: "single_elimination" } })
  def undo(round) = @staff.delete(organizer_tournament_round_path(@event, round))

  def report(pod, winner)
    @staff.post organizer_tournament_round_pod_results_path(@event, pod.round, pod),
                params: { result: { type: "Win", event_participant_id: winner.id } }
  end

  def remove(penalty)
    entry = @event.event_participants.find_by!(player: penalty.player)
    @staff.delete organizer_tournament_event_participant_infraction_path(@event, entry, penalty)
  end

  # Every table of the round has a result.
  def play(round)
    round.pods.reload.each do |pod|
      Results::Apply.call(pod: pod, type: "Win", winner: pod.event_participants.first, by: @owner)
    end
  end

  # Round 1 closed, and the second one out.
  def second_round
    play(@round)
    Round.find(@round.id).close!
    @event.rounds.find_by!(number: 2).tap { |round| round.update!(published: true, started_at: Time.current) }
  end

  # Round 1 closed with a match loss in it.
  def penalised_seat
    play(@round)
    Round.find(@round.id).close!
    pod = @round.pods.order(:number).first
    Infraction.create!(player: pod.event_participants.last.player, event: @event, pod: pod, description: "Late",
                       penalty: :match_loss)
  end

  # What a computer played on from here (the block goes before its copy), checked and waiting to be written. held:
  # the event is, from the answer on; without that, as for a button pressed just before it.
  def ready_update(held: false) # rubocop:disable Metrics/AbcSize
    yield
    body = played_without_internet(@event)
    log = NoInternet::Log.new(body["log"], event_id: @event.id)
    update = NoInternet::Update.receive(@event, log: log, played: NoInternet::Played.new(body["played"], code: log.end),
                                                by: @owner)
    update.work
    assert_equal "ready", update.reload.state
    update.apply!(by: @owner)
    @event.with_lock { NoInternet::Hold.release(@event, reason: "left") } unless held
    [NoInternet::Update.find(update.id), body]
  end

  # The first one is waiting at the event's row when the second one starts.
  def one_behind_the_other(first, second)
    held(Event, @event.id) do
      [first, second].each_with_object([]) { |act, threads| settle(threads << request(&act)) }
    end
  end

  # The block starts what waits for that row; let go of, all of it goes on.
  def held(model, id)
    model.transaction do
      model.lock.find(id)
      yield
    end.each(&:value)
  end

  def request(&act) = Thread.new { Rails.application.executor.wrap(&act) }

  # Until every one of them is over or waits for the database.
  def settle(threads)
    Timeout.timeout(20) { sleep 0.02 until waiting >= threads.count(&:alive?) }
  end

  # Inside a transaction the activity is read once and kept, unless it is cleared.
  def waiting
    Event.connection.execute("SELECT pg_stat_clear_snapshot()")
    Event.connection.uncached do
      Event.connection.select_value(<<~SQL.squish)
        SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'
      SQL
    end
  end
end
