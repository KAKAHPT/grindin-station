# frozen_string_literal: true

require "test_helper"

# Two people at one table in the same instant: both are served, nothing they did is lost. Real requests on real
# connections, so no wrapping transaction; the test removes what it made.
class SameTableAtOnceTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  self.use_transactional_tests = false

  setup do
    @started = Time.current
    @players = Player.pluck(:id)
    @organizer = event_organizers(:standard_organizer)
  end

  teardown do
    [Tournament, League].each { |model| model.where(created_at: @started..).find_each(&:destroy!) }
    users = Player.where.not(id: @players).filter_map(&:user)
    Player.where.not(id: @players).find_each(&:destroy!)
    users.each(&:destroy!)
    [Notification, AuditEvent, Session].each { |model| model.where(created_at: @started..).delete_all }
  end

  test "a tournament's staff enter a result while a judge gives a match loss" do
    event = TournamentBuilder.build(players: 4, organizer: @organizer)
    round =
      event.rounds.create!(type: SwissRound, number: 1).tap do |r|
        r.update!(published: true, started_at: Time.current)
      end
    pod = round.pods.sole
    winner, *, late = pod.seatings.map(&:event_participant)
    staff, judge = Array.new(2) { browser(users(:organizer_user)) }
    one_behind_the_other(
      event,
      lambda {
        staff.post organizer_tournament_round_pod_results_path(event, round, pod),
                   params: { result: { type: "Win", event_participant_id: winner.id } }
      },
      -> { judge.post organizer_tournament_infractions_path(event), params: { infraction: match_loss(pod, late) } }
    )

    assert_equal([302, 302], [staff, judge].map { |person| person.response.status })
    assert_equal({ "Win" => 1, "Loss" => 2, "Penalty" => 1 }, Result.current.where(round: round).pluck(:type).tally)
  end

  test "a match loss is taken back at a league's table while its winner reports" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer)
    winner, *, late = league.event_participants.to_a
    pod = LeagueBuilder.fill_table!(league, league.event_participants.to_a)
    penalty = Infraction.create!(event: league, **match_loss(pod, late), player: late.player)
    judge = browser(users(:organizer_user))
    player = browser(winner.player.user)
    one_behind_the_other(
      league,
      -> { judge.delete organizer_league_event_participant_infraction_path(league, late, penalty) },
      -> { player.post report_league_table_path(league, pod.league_table), params: { result: "win" } }
    )

    assert_equal I18n.t("organizer.infractions.removed"), judge.flash[:notice]
    assert_predicate pod.reload, :finished?
    assert_not Infraction.exists?(penalty.id)
  end

  test "an old result of a league is corrected while one of its players takes the fourth seat of a table" do
    league, first, table = league_with_a_table_of_three
    now_won, fourth = league.event_participants.order(:created_at).last(2)
    staff = browser(users(:organizer_user))
    player = browser(fourth.player.user)
    one_behind_the_other(
      league,
      -> { staff.patch pod_result_organizer_league_path(league, pod_id: first.id), params: { result: now_won.id } },
      -> { player.post join_league_table_path(league, table) }
    )

    assert_equal I18n.t("league_desk.n_result"), staff.flash[:notice]
    assert_equal [now_won.id], Win.current.where(round: first.round).pluck(:event_participant_id)
    assert_predicate table.reload, :filled?
  end

  test "a player takes the fourth seat of a table while a judge gives a match loss at another" do
    league, first, table = league_with_a_table_of_three
    fourth = league.event_participants.order(:created_at).last
    judge = browser(users(:organizer_user))
    player = browser(fourth.player.user)
    one_behind_the_other(
      league,
      -> { player.post join_league_table_path(league, table) },
      lambda {
        judge.post organizer_league_infractions_path(league),
                   params: { infraction: match_loss(first, first.seatings.last.event_participant) }
      }
    )

    assert_predicate table.reload, :filled?
    assert_equal 1, Infraction.where(event: league).count
  end

  test "a site admin closes a league while a player joins one of its tables" do
    league, _first, table = league_with_a_table_of_three
    fourth = league.event_participants.order(:created_at).last
    player = browser(fourth.player.user)
    one_behind_the_other(
      league,
      -> { player.post join_league_table_path(league, table) },
      -> { Events::Control.take(League.find(league.id), "close", by: users(:organizer_user)) }
    )

    assert_predicate table.reload, :filled?
    assert_predicate league.reload, :closing?
  end

  private

  def match_loss(pod, participant)
    { pod_id: pod.id, player_id: participant.player_id, kind: "unsporting_conduct", category: "major",
      penalty: "match_loss", description: "teste" }
  end

  # The fifth player won the second game, without the fourth: their points follow the first game's winner.
  def league_with_a_table_of_three # rubocop:disable Metrics/AbcSize
    league = LeagueBuilder.build(players: 5, organizer: @organizer)
    players = league.event_participants.order(:created_at).to_a
    first = LeagueBuilder.fill_table!(league, players.first(4))
    Results::Apply.call(pod: first, type: "Win", winner: players.first)
    second = LeagueBuilder.fill_table!(league, players.values_at(0, 1, 2, 4).each(&:reload))
    Results::Apply.call(pod: second, type: "Win", winner: players.last)
    table = Leagues::Tables::Open.call(league: league, participant: players[0].reload)
    players[1..2].each { |player| Leagues::Tables::Join.call(table: table, participant: player.reload) }
    [league, first, table]
  end

  def browser(user)
    user.update!(password: "password123")
    ActionDispatch::Integration::Session.new(Rails.application).tap do |person|
      person.post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end

  # Somebody else has the event for a moment: the first request waits for it, then the second one.
  def one_behind_the_other(event, *acts)
    Event.transaction do
      Event.lock(Round::STEP_LOCK).find(event.id)
      acts.each_with_object([]) do |act, threads|
        threads << Thread.new { Rails.application.executor.wrap(&act) }
        Timeout.timeout(20) { sleep 0.02 until waiting >= threads.count(&:alive?) }
      end
    end.each(&:join)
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
