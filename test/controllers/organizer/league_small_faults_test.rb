# frozen_string_literal: true

require "test_helper"

# The league desk's faults found in the night of tests of 2026-12-25.
class LeagueSmallFaultsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  FORM = { name: "Liga da Loja", start_time: "2027-02-12T20:00", end_time: "2027-03-13T02:00", wager_percentage: "10",
           play_mode: "open_tables", round_minutes: "75" }.freeze

  setup do
    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
  end

  { "a blank clock" => { round_minutes: "" }, "a clock of 0" => { round_minutes: "0" },
    "eleven digits of starting points" => { starting_points: "99999999999" },
    "a minimum above the maximum" => { minimum_participants: "16", maximum_participants: "8" },
    "an end before the start" => { end_time: "2027-02-01T20:00" } }.each do |what, fields|
    test "#{what} brings the form back" do
      assert_no_difference("League.count") { post organizer_leagues_path, params: { league: FORM.merge(fields) } }

      assert_response :unprocessable_entity
      assert_select "input[name='league[name]'][value=?]", "Liga da Loja"
      assert_no_match(/translation missing/i, response.body)
    end
  end

  test "a new league offers only the tables the players open" do
    get new_organizer_league_path

    assert_equal %w[open_tables], css_select("select[name='league[play_mode]'] option").pluck("value")
  end

  test "a league whose organizer creates the tables keeps its choice" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), play_mode: :pickup)
    get edit_organizer_league_path(league)

    assert_equal %w[open_tables pickup], css_select("select[name='league[play_mode]'] option").pluck("value")
  end

  test "the organizer cancels a league from its Edit tab, and its players are told" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    get organizer_league_path(league, tab: "edit")
    assert_select "[data-danger-zone] form[data-turbo-confirm] input[name=to][value=canceled]"

    patch transition_organizer_league_path(league), params: { to: "canceled" }
    assert_predicate league.reload, :canceled?
    assert_equal league.event_participants.filter_map { |entry| entry.player.user_id }.sort,
                 Notification.where(kind: "event_canceled", subject: league).pluck(:user_id).sort
  end

  test "a finished league is not canceled" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    patch transition_organizer_league_path(league), params: { to: "canceled" }

    assert_predicate league.reload, :finished?
    assert_equal I18n.t("league_desk.e_transition"), flash[:alert]
  end

  test "a league that cannot start for a reason of its own says which" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                 state: :registration_closed)
    league.update_columns(online: true, registration_mode: "discord", discord_invite_url: nil) # rubocop:disable Rails/SkipsModelValidations
    reason = league.reload.tap { |copy| copy.state = :play }.tap(&:valid?).errors.full_messages.to_sentence
    patch transition_organizer_league_path(league), params: { to: "play" }

    assert_predicate reason, :present?
    assert_equal reason, flash[:alert]
  end

  test "the league page of a player with games lost asks for their rounds once" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    players = league.event_participants.to_a
    2.times { Results::Apply.call(pod: LeagueBuilder.fill_table!(league, players), type: "Win", winner: players.first) }
    reset!
    user = players.last.player.user.tap { |account| account.update!(password: "password123") }
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    get league_path(league.slug)

    assert_response :success
  end

  test "closing the final asks first and names who wins" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), top_cut_size: 4,
                                 min_games_for_cut: 1)
    players = league.event_participants.to_a
    Results::Apply.call(pod: LeagueBuilder.fill_table!(league, players), type: "Win", winner: players.first)
    %i[close make_cut].each { |step| Leagues::Lifecycle.public_send(step, league.reload, by: users(:organizer_user)) }
    final = LeagueCutRound.find_by!(event: league).pods.sole
    winner = final.seatings.first.event_participant
    Results::Apply.call(pod: final, type: "Win", winner: winner)
    get organizer_league_path(league)

    assert_equal I18n.t("league_desk.confirm_close_final", names: winner.name),
                 css_select("form[data-close-cut-round]").first["data-turbo-confirm"]
  end

  test "a final whose winner was disqualified stays open until another winner is entered" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), top_cut_size: 4,
                                 min_games_for_cut: 1)
    players = league.event_participants.to_a
    Results::Apply.call(pod: LeagueBuilder.fill_table!(league, players), type: "Win", winner: players.first)
    %i[close make_cut].each { |step| Leagues::Lifecycle.public_send(step, league.reload, by: users(:organizer_user)) }
    round = LeagueCutRound.find_by!(event: league)
    first, second = round.pods.sole.seatings.map(&:event_participant)
    Results::Apply.call(pod: round.pods.sole, type: "Win", winner: first)
    Infraction.create!(event: league, pod: round.pods.sole, player: first.player, kind: "unsporting_conduct",
                       category: "cheating", penalty: "disqualification", description: "x")
    get organizer_league_path(league)
    assert_select "form[data-close-cut-round]:not([data-turbo-confirm])"

    patch close_cut_round_organizer_league_path(league, round_id: round.id)
    assert_equal I18n.t("rounds.cannot_close", tables: "1"), flash[:alert]
    assert_predicate league.reload, :finals?
    patch pod_result_organizer_league_path(league, pod_id: round.pods.sole.id), params: { result: second.id }
    patch close_cut_round_organizer_league_path(league, round_id: round.id)
    assert_predicate league.reload, :finished?
    assert_equal second.id, league.event_participants.find_by(final_position: 1).id
  end

  test "a league with old numbers still starts, and a mistyped end year is refused" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                 state: :registration_closed)
    league.update_columns(max_games_per_week: 0, min_games_for_cut: 99_999_999) # rubocop:disable Rails/SkipsModelValidations
    patch organizer_league_path(league), params: { league: { end_time: "20270-01-01" } }
    assert_response :unprocessable_entity
    patch transition_organizer_league_path(league), params: { to: "play" }

    assert_predicate league.reload, :play?
  end

  test "a league canceled meanwhile is not started nor closed by a page left open" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    stale = League.find(league.id)
    Leagues::Lifecycle.cancel(league, by: users(:organizer_user))

    %i[close start reopen].each do |step|
      assert_raises(Leagues::Lifecycle::NotAllowed) { Leagues::Lifecycle.public_send(step, stale, by: users(:organizer_user)) }
    end
    assert_predicate league.reload, :canceled?
  end

  test "a canceled table takes its notices with it" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    pod = LeagueBuilder.fill_table!(league, league.event_participants.to_a)
    Notify.create_for([users(:player_one).id], kind: "league_table_full", subject: pod)
    Leagues::Tables::DecideCancel.void(table: pod.league_table, by: users(:organizer_user), reason: "Faltou gente")

    assert_not Notification.exists?(kind: "league_table_full")
  end
end
