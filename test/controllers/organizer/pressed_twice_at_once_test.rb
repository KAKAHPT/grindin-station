# frozen_string_literal: true

require "test_helper"

module Organizer
  # Two staff take the same step of an event at the same moment: it happens once and both get a page, never an error.
  # Real requests on real connections, so no wrapping transaction; the test removes what it made.
  class PressedTwiceAtOnceTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    self.use_transactional_tests = false

    setup do
      @started = Time.current
      @players = Player.pluck(:id)
      @organizer = event_organizers(:standard_organizer)
      @staff = Array.new(2) { staff_session }
    end

    teardown do
      [Tournament, League].each { |model| model.where(created_at: @started..).find_each(&:destroy!) }
      users = Player.where.not(id: @players).filter_map(&:user)
      Player.where.not(id: @players).find_each(&:destroy!)
      users.each(&:destroy!)
      [Notification, AuditEvent, Session].each { |model| model.where(created_at: @started..).delete_all }
    end

    # One test for each kind of event: every one of them loads the fixtures again.
    test "a tournament: the cut is made once, each cut round closes once, and it finishes once" do
      tournament(players: 16, cut: 16, road_ticket_count: 1)

      together { |staff| step(staff, "single_elimination") }
      assert_equal [1, 2], numbers
      assert_equal 1, audits("event_state_changed")

      cut = play_latest
      together { |staff| close(staff, cut) }
      assert_equal [1, 2, 3], numbers
      assert_equal 1, audits("round_closed")

      final = play_latest
      finishes = count_jobs(Tournaments::FinishTournamentJob) { together { |staff| close(staff, final) } }
      assert_equal [1, 1], [finishes, audits("round_closed")]
      assert_finished_once

      tournament(players: 8, cut: 4)
      finishes = count_jobs(Tournaments::FinishTournamentJob) { together { |staff| step(staff, "finished") } }
      assert_equal [1, 1], [finishes, audits("event_state_changed")], "Finish without cut"
    end

    test "a league: the cut is made once, each of its rounds closes once, and it finishes once" do
      league(players: 16)
      together { |staff| make_cut(staff) }
      assert_equal [1], numbers
      assert_equal 1, audits("event_state_changed")

      cut = play_latest
      together { |staff| close_cut(staff, cut) }
      assert_equal [1, 2], numbers

      final = play_latest
      finishes = count_jobs(Leagues::FinishLeagueJob) { together { |staff| close_cut(staff, final) } }
      assert_equal 1, finishes
      assert_equal [1, 2], numbers
      assert_predicate @event.reload, :finished?

      league(players: 4, min_games_for_cut: 1)
      finishes = count_jobs(Leagues::FinishLeagueJob) { together { |staff| make_cut(staff) } }
      assert_equal [1, 1], [finishes, audits("event_state_changed")], "nobody qualified"
    end

    test "steps and settings pressed over each other: each finds the event as the other left it" do
      # The settings page was drawn before the start: its rounds and points are locked by the time they are saved.
      start_waiting(players: 8)
      settings = { swiss_rounds_count: 5, points_win: 3 }
      one_behind_the_other(-> { step(@staff.first, "swiss") }, -> { save(@staff.last, settings) })
      assert_equal [302, 422], statuses
      assert_equal ["swiss", 2, 7], @event.reload.values_at(:state, :swiss_rounds_count, :points_win)

      # Make cut and Finish without cut together: the cut is made and goes on.
      tournament(players: 8, cut: 4)
      one_behind_the_other(-> { step(@staff.first, "single_elimination") }, -> { step(@staff.last, "finished") })
      assert_equal [302, 302], statuses
      assert_equal ["single_elimination", [1, 2]], [@event.reload.state, numbers]

      # The final closed and undone together: closed first, it stays.
      final = play_latest
      one_behind_the_other(-> { close(@staff.first, final) }, -> { undo(@staff.last, final) })
      assert_equal [302, 302], statuses
      assert_equal ["finished", [1, 2]], [@event.reload.state, numbers]
      assert_equal I18n.t("rounds.cannot_undo_finished"), @staff.last.flash[:alert]
    end

    # rubocop:disable-next Metrics/BlockLength -- one event, each step pressed over another
    test "a round closed while a penalty is taken back, or it is undone: no empty seat, no missing round" do
      tournament(players: 16, cut: 16)
      step(@staff.first, "single_elimination")
      cut = play_latest
      seat = cut.pods.first.seatings.last.event_participant
      late = { player: seat.player, event: @event, pod: cut.pods.first, description: "Late", penalty: :match_loss }
      penalty = Infraction.create!(late)

      one_behind_the_other(-> { remove(@staff.last, penalty, seat) }, -> { close(@staff.first, cut) })
      assert_equal [302, 302], statuses, "somebody won the table, so the seat lost there and the round closes"
      assert_equal %w[Eliminated], Result.current.where(round: cut, event_participant: seat).pluck(:type)
      assert_equal [1, 2, 3], numbers
      undo(@staff.first, @event.rounds.find_by!(number: 3))

      # Closed first: the seat takes what the table says, and the round that waits is there once.
      play_latest
      penalty = Infraction.create!(late)
      one_behind_the_other(-> { close(@staff.first, cut) }, -> { remove(@staff.last, penalty, seat) })
      assert_equal [302, 302], statuses
      assert_equal %w[Eliminated], Result.current.where(round: cut, event_participant: seat).pluck(:type)
      assert_equal [1, 2, 3], numbers
      undo(@staff.first, @event.rounds.find_by!(number: 3))

      play_latest
      one_behind_the_other(-> { close(@staff.first, cut) }, -> { undo(@staff.last, cut) })
      assert_equal [302, 302], statuses
      assert_equal [[1, 2, 3], 3], [numbers, @event.reload.rounds_count]
      assert_equal I18n.t("rounds.cannot_undo_older"), @staff.last.flash[:alert]

      # Two staff undo the same round: once, and the second lands on the round that is the latest now.
      together { |staff| undo(staff, @event.rounds.find_by!(number: 3)) }
      assert_equal [[1, 2], 1], [numbers, audits("round_undone")]
      @staff.each { |staff| assert_equal organizer_tournament_round_url(@event, cut), staff.response.location }
    end

    private

    # Both requests are held at the event's row until both wait for the database: each has read the event as it was.
    def together
      held_at_the_event { @staff.map { |staff| request { yield staff } }.tap { |threads| settle(threads) } }
      assert_equal [302, 302], statuses, "both are taken to a page"
    end

    # The first one is waiting at the event's row when the second one starts.
    def one_behind_the_other(first, second)
      held_at_the_event { [first, second].each_with_object([]) { |act, threads| settle(threads << request(&act)) } }
    end

    def held_at_the_event
      Event.transaction do
        Event.lock.find(@event.id)
        yield
      end.each(&:join)
    end

    def request(&act) = Thread.new { Rails.application.executor.wrap(&act) }

    def statuses = @staff.map { |staff| staff.response.status }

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

    def staff_session
      ActionDispatch::Integration::Session.new(Rails.application).tap do |staff|
        staff.post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                                      password: "password123" } }
      end
    end

    # The swiss is one round, played and closed.
    def tournament(players:, cut:, **settings)
      @event = TournamentBuilder.build(players: players, organizer: @organizer)
      @event.update_columns(swiss_rounds_count: 1, top_cut_size: cut, **settings) # rubocop:disable Rails/SkipsModelValidations
      swiss = @event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(@event, winners: swiss.pods.to_h { |pod| [pod.number, 0] })
    end

    def start_waiting(players:)
      @event = TournamentBuilder.build(players: players, organizer: @organizer, state: :registration_closed)
      @event.update_columns(swiss_rounds_count: 2, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
    end

    def save(staff, settings) = staff.patch(organizer_tournament_path(@event), params: { tournament: settings })

    def league(players:, min_games_for_cut: 0)
      @event = LeagueBuilder.build(players: players, organizer: @organizer, state: :closed, top_cut_size: 16,
                                   min_games_for_cut: min_games_for_cut)
    end

    # Publishes the latest round and gives every table its winner.
    def play_latest
      round = Round.where(event_id: @event.id).order(:number).last
      round.update!(published: true, started_at: Time.current)
      round.pods.each do |pod|
        Results::Apply.call(pod: pod, type: "Win", winner: pod.seatings.first.event_participant)
      end
      AuditEvent.where(event_id: @event.id).delete_all
      round
    end

    def assert_finished_once
      assert_predicate @event.reload, :finished?
      assert_equal 1, Post.where(event: @event, kind: "result").count
      assert_equal 1, Notification.where(kind: "road_tickets_due", subject: @event).count
      assert_equal (1..16).to_a, @event.event_participants.pluck(:final_position).sort
    end

    def close(staff, round)
      staff.patch organizer_tournament_round_path(@event, round), params: { round: { action: "close" } }
    end

    def undo(staff, round) = staff.delete(organizer_tournament_round_path(@event, round))

    def remove(staff, penalty, seat)
      staff.delete organizer_tournament_event_participant_infraction_path(@event, seat, penalty)
    end

    def make_cut(staff) = staff.patch(transition_organizer_league_path(@event), params: { to: "finals" })

    def close_cut(staff, round)
      staff.patch close_cut_round_organizer_league_path(@event, round_id: round.id)
    end

    def step(staff, state) = staff.patch(organizer_tournament_path(@event), params: { tournament: { state: state } })

    def numbers = Round.where(event_id: @event.id).order(:number).pluck(:number)

    def audits(action) = AuditEvent.where(action: action, event_id: @event.id).count

    def count_jobs(job, &block)
      count = Concurrent::AtomicFixnum.new
      counter = ->(*, payload) { count.increment if payload[:job].is_a?(job) }
      ActiveSupport::Notifications.subscribed(counter, "perform.active_job", &block)
      count.value
    end
  end
end
