# frozen_string_literal: true

require "test_helper"

# Deck checks of one table in the same instant: the table gets the time once and every check is kept. Real requests on
# real connections, so no wrapping transaction; the test removes what it made.
class DeckCheckAtOnceTest < ActionDispatch::IntegrationTest
  self.use_transactional_tests = false

  setup do
    @started = Time.current
    @players = Player.pluck(:id)
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @round = @event.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    @pod = @round.pods.sole
    @seated = @pod.seatings.map(&:event_participant)
  end

  teardown do
    Tournament.where(created_at: @started..).find_each(&:destroy!)
    users = Player.where.not(id: @players).filter_map(&:user)
    Player.where.not(id: @players).find_each(&:destroy!)
    users.each(&:destroy!)
    [Notification, AuditEvent, Session].each { |model| model.where(created_at: @started..).delete_all }
  end

  test "two judges save a check of the same table at once" do
    first, second = Array.new(2) { judge }
    behind_each_other(-> { check(first, @seated[0]) }, -> { check(second, @seated[1]) })

    assert_equal([303, 303], [first, second].map { |person| person.response.status })
    assert_equal [13, [nil, 13]], [@pod.reload.extra_time, DeckCheck.pluck(:time_given).sort_by(&:to_i)]
    assert_equal I18n.t("rounds.extra_time_set", table: "Table 1", minutes: 13), first.flash[:notice]
    assert_match "The table had already got 13 minutes", second.flash[:alert]
  end

  test "the table's result arrives while a judge saves the check" do
    staff, late = Array.new(2) { judge }
    behind_each_other(
      lambda {
        staff.post organizer_tournament_round_pod_results_path(@event, @round, @pod),
                   params: { result: { type: "Win", event_participant_id: @seated[0].id } }
      },
      -> { check(late, @seated[1]) }
    )

    assert_predicate @pod.reload, :finished?
    assert_equal [0, 1], [@pod.extra_time, DeckCheck.count]
    assert_match "The table is not playing any more", late.flash[:alert]
  end

  private

  def check(person, participant)
    person.post organizer_tournament_deck_checks_path(@event), params: {
      deck_check: { event_participant_id: participant.id, pod_id: @pod.id, outcome: "ok", give_time: "1",
                    minutes: "13", known_time: "0" }
    }
  end

  def judge
    user = users(:organizer_user).tap { |person| person.update!(password: "password123") }
    ActionDispatch::Integration::Session.new(Rails.application).tap do |person|
      person.post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end

  # Somebody else has the table for a moment: the first request waits for it, then the second one.
  def behind_each_other(*acts)
    Pod.transaction do
      Pod.lock.find(@pod.id)
      acts.each_with_object([]) do |act, threads|
        threads << Thread.new { Rails.application.executor.wrap(&act) }
        Timeout.timeout(20) { sleep 0.02 until waiting >= threads.count(&:alive?) }
      end
    end.each(&:join)
  end

  # Inside a transaction the activity is read once and kept, unless it is cleared.
  def waiting
    Pod.connection.execute("SELECT pg_stat_clear_snapshot()")
    Pod.connection.uncached do
      Pod.connection.select_value(<<~SQL.squish)
        SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'
      SQL
    end
  end
end
