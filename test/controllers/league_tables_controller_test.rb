# frozen_string_literal: true

require "test_helper"

class LeagueTablesControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @league = LeagueBuilder.build(players: 5, organizer: event_organizers(:standard_organizer))
    @players = @league.event_participants.order(:created_at).to_a
    @users =
      @players.map do |participant|
        user = User.create!(name: participant.name, email_address: "conta-#{SecureRandom.hex(4)}@example.com",
                            password: "password123", confirmed_at: Time.current)
        participant.update!(player: user.player)
        user
      end
  end

  test "My round offers the live counter, its clock only a Start round button until the table starts it" do
    LeagueBuilder.fill_table!(@league, @players.first(4))
    table = @league.league_tables.sole

    as(0) do
      get league_path(@league, tab: "mine")
      assert_select "[data-league-counter] [data-open-clock]", 1
      # One for each side of the table.
      assert_select "dialog.lcx [data-counter-start]", 2
      assert_select "dialog.lcx .lcx-clock-time", 0

      post clock_league_table_path(@league, table)
      get league_path(@league, tab: "mine")
      assert_select "dialog.lcx [data-counter-start]", 0
      assert_select "dialog.lcx .lcx-clock-time", 2

      @league.update!(live_counter_enabled: false)
      table.pod.update!(clock_started_at: nil)
      get league_path(@league, tab: "mine")
      assert_select "[data-open-clock]", 0
      assert_select "[data-my-table] [data-counter-start]", 1
    end
  end

  test "My round asks someone not in the league to sign up first, in words" do
    outsider = User.create!(name: "Fora", email_address: "fora-#{SecureRandom.hex(4)}@example.com",
                            password: "password123", confirmed_at: Time.current)
    post session_path, params: { session: { email_address: outsider.email_address, password: "password123" } }
    get league_path(@league, tab: "mine")
    assert_select "p", text: I18n.t("leagues.tables.enrol_first")
    assert_no_match(/translation missing|Enrol First/i, response.body)
  end

  test "pods of three: the opener of a table of three starts it from My round" do
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])
    @players[1..2].each { |participant| Leagues::Tables::Join.call(table: table, participant: participant) }

    as(0) do
      get league_path(@league, tab: "mine")
      assert_select "[data-start-three]", 0

      @league.update!(pods_of_three: true)
      get league_path(@league, tab: "mine")
      assert_select "[data-start-three]", 1

      post start_three_league_table_path(@league, table)
      assert_redirected_to league_path(@league.slug, tab: "mine")
      assert_predicate table.reload, :filled?
      assert_equal 3, table.pod.seatings.count
    end
    as(1) do
      get league_path(@league, tab: "mine")
      assert_select "[data-start-three]", 0
    end
  end

  # Tables' title says In play and Games holds only finished games, so their cards say no state; a
  # drawn game says Draw.
  test "the league's tables say no state, only Draw" do
    pod = LeagueBuilder.fill_table!(@league, @players.first(4))
    get league_path(@league, tab: "tables")
    assert_select "[data-tables-in-play] .px-head", text: pod.round.display_name

    Results::Apply.call(pod: pod, type: "Draw", winner: nil)
    get league_path(@league, tab: "played")
    assert_select "[data-league-table].px-draw .px-head", text: "#{pod.round.display_name} Draw"
  end

  # The sentence by Open a table says how a table starts, also with three where the league allows it.
  test "the Tables tab says with how many players a table starts" do
    as(0) do
      get league_path(@league, tab: "tables")
      assert_select "[data-open-table] p", text: "A table starts with four players."

      @league.update!(pods_of_three: true)
      get league_path(@league, tab: "tables")
      assert_select "[data-open-table] p", text: "A table starts with four players, or three if you choose."
    end
  end

  test "a visitor sees the tables tab without buttons" do
    Leagues::Tables::Open.call(league: @league, participant: @players[0])

    get league_path(@league, tab: "tables")

    assert_response :success
    assert_select "[data-waiting-table]", 1
    assert_select "[data-waiting-table] form", 0
    assert_select "[data-waiting-table] a[data-join-sign-in][href=?]",
                  new_session_path(return_to: league_path(@league, tab: "tables"))
    assert_select "[data-tables-visitor]"
    get league_path(@league)
    assert_select "[data-league-rounds]", 0
  end

  test "the other three are told when a result is reported, and the buttons ask first" do
    LeagueBuilder.fill_table!(@league, @players.first(4))
    table = @league.league_tables.sole

    as(1) do
      get league_path(@league, tab: "mine")
      assert_select "form[data-report=win][data-turbo-confirm]"
      assert_select "form[data-report=draw][data-turbo-confirm]"
      assert_difference -> { Notification.where(kind: "league_result_reported").count }, 3 do
        post report_league_table_path(@league, table), params: { result: "draw" }
      end
    end

    told = Notification.where(kind: "league_result_reported").pluck(:user_id)
    assert_equal [@users[0], @users[2], @users[3]].map(&:id).sort, told.sort
    as(0) do
      get notifications_path
      assert_response :success
    end
  end

  test "a league that asks for it waits for another player to confirm the result" do # rubocop:disable Metrics/BlockLength
    @league.update!(result_confirmation: "one")
    LeagueBuilder.fill_table!(@league, @players.first(4))
    table = @league.league_tables.sole

    as(1) do
      assert_difference -> { Notification.where(kind: "league_confirm_result").count }, 3 do
        post report_league_table_path(@league, table), params: { result: "win" }
      end
      assert_redirected_to league_path(@league.slug, tab: "mine")
    end
    assert_not table.pod.reload.finished?
    as(1) do
      get league_path(@league, tab: "mine")
      assert_select "[data-result-state=pending]"
      assert_select "form[data-confirm-result]", 0
    end
    as(2) do
      post report_league_table_path(@league, table), params: { result: "draw" }
      assert_not table.pod.reload.disputed?
      get league_path(@league, tab: "mine")
      assert_select "form[data-confirm-result]"
      assert_select "form[data-wrong-result]"
      post confirm_league_table_path(@league, table)
      assert_redirected_to league_path(@league.slug, tab: "played")
    end

    assert table.pod.reload.finished?
    assert_equal 1, @players[1].reload.number_of_wins
  end

  test "a reported result said to be wrong goes to the staff, who keep it or correct it" do
    @league.update!(result_confirmation: "one")
    LeagueBuilder.fill_table!(@league, @players.first(4))
    table = @league.league_tables.sole
    as(1) { post report_league_table_path(@league, table), params: { result: "win" } }
    as(2) { post correction_league_table_path(@league, table), params: { reason: "I won" } }

    assert table.reload.correction_pending?
    travel_to(25.hours.from_now) { Leagues::AcceptPendingJob.perform_now }
    assert_not table.pod.reload.finished?
    Leagues::Tables::ResolveCorrection.call(table: table, by: @league.event_organizer.user, result: "keep")

    assert table.pod.reload.finished?
    assert_nil table.pod.pending_result
    assert_equal 1, @players[1].reload.number_of_wins
  end

  test "a reported result nobody answers is accepted after a day" do
    @league.update!(result_confirmation: "one")
    LeagueBuilder.fill_table!(@league, @players.first(4))
    table = @league.league_tables.sole
    as(0) { post report_league_table_path(@league, table), params: { result: "draw" } }

    travel_to(23.hours.from_now) { Leagues::AcceptPendingJob.perform_now }
    assert_not table.pod.reload.finished?
    travel_to(25.hours.from_now) { Leagues::AcceptPendingJob.perform_now }

    assert table.pod.reload.finished?
    assert_equal 1, @players[0].reload.number_of_draws
  end

  test "the running clock sits at the top of the page and the standings show the opponents' win rate" do # rubocop:disable Metrics/BlockLength
    LeagueBuilder.fill_table!(@league, @players.first(4))
    table = @league.league_tables.sole
    as(0) do
      post clock_league_table_path(@league, table)
      get league_path(@league, tab: "mine")
      assert_select "[data-my-table] [data-table-clock]", 0
      assert_select "[data-table-clock]", 1
      table.pod.update!(clock_started_at: (@league.round_minutes + 1).minutes.ago, extra_time: 5)
      get league_path(@league, tab: "mine")
      assert_select "[data-table-clock][data-big-timer-extra-value='300'] .clk-extra", text: /\AExtra time 0[34]:\d\d\z/
      assert_select "[data-my-games] [data-path-round]", 0
      post report_league_table_path(@league, table), params: { result: "win" }
      get league_path(@league, tab: "mine")
      # My games read like the Player path (2026-12-05): the numbers, then one card per game; the other
      # players open their own path in the standings' dialog.
      assert_select "[data-my-games] [data-player-path='#{@players[0].id}'] [data-path-stats]"
      assert_select "[data-my-games] .path-head", 0
      assert_select "[data-my-games] [data-path-result=win]", 1
      assert_select "[data-my-games] [data-path-round] a[data-turbo-frame=player_path]", 3
      assert_select "[data-player-path-dialog] turbo-frame#player_path"
      assert_select "[data-league-me] [data-league-win-rate]", text: "100%"
      get league_path(@league, tab: "standings")
      assert_select "[data-league-row='#{@players[0].id}'] [data-league-opponents-win-rate]", text: "0.0%"
      assert_select "[data-league-row='#{@players[1].id}'] [data-league-opponents-win-rate]", text: "33.3%"
      assert_select "[data-league-row='#{@players[4].id}'] [data-league-opponents-win-rate]", text: "–"
    end
    as(1) do
      get league_path(@league, tab: "mine")
      assert_select "[data-my-games] [data-path-result=loss]", 1
      assert_select "[data-my-games] [data-path-lost-to] a[data-turbo-frame=player_path]", text: @players[0].name
      get league_path(@league, tab: "feed")
      assert_select "[data-league-feed] [data-feed-game=win] b", text: @players[0].name
      assert_select "[data-league-feed] [data-feed-game=win] .fd-event", text: "Game 1"
      assert_select "[data-league-feed] [data-feed-game=win] .fd-body", text: /\AWon against .*#{@players[1].name}/
      assert_select "[data-topbar] [data-user-menu] [data-user-menu-panel] a", text: "Logout"
    end
  end

  test "the feed's initials are the person's, also with both names on the page" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    players = league.event_participants.order(:created_at).to_a
    user = players[0].player.user
    user.update!(name: "Rita")
    Identity.create!(user: user, provider: "discord", uid: "77", name: "rita123")
    league.update!(player_names: "both")
    pod = LeagueBuilder.fill_table!(league, players)
    Results::Report.call(pod: pod, participant: players[0], type: "Win", winner: players[0])

    get league_path(league, tab: "feed")

    assert_select "[data-feed-game=win] .fd-av", text: "R"
  end

  test "a draw on the feed names the four who played, and nobody as the winner" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    players = league.event_participants.order(:created_at).to_a
    pod = LeagueBuilder.fill_table!(league, players)
    Results::Report.call(pod: pod, participant: players[0], type: "Draw", winner: nil)

    get league_path(league, tab: "feed")

    assert_select "[data-feed-game=draw] b", text: "Draw"
    players.each { |player| assert_select "[data-feed-game=draw] .fd-body", text: /#{player.name}/ }
  end

  test "the standings show 20 places a page and the feed the latest 15 results" do
    league = LeagueBuilder.build(players: 22, organizer: event_organizers(:standard_organizer))

    get league_path(league, tab: "standings")
    assert_select "[data-league-row]", 20
    assert_select "[data-standings-pages] a[href*='page=2']"
    get league_path(league, tab: "standings", page: 2)
    assert_select "[data-league-row]", 2
    assert_select "[data-league-row] td:first-child", text: "21"
    assert_equal 15, LeaguesController::FEED_SIZE
  end

  test "the standings search narrows the list and every row keeps its place" do
    league = LeagueBuilder.build(players: 6, organizer: event_organizers(:standard_organizer))
    order = league.standings_order
    target = order[3]

    get league_path(league, tab: "standings", q: target.name.upcase)
    assert_select "[data-league-row]", 1
    assert_select "[data-league-row='#{target.id}'] td:first-child", text: "4"

    get league_path(league, tab: "standings", q: "zzz-nobody")
    assert_select "[data-league-row]", 0
    assert_select "[data-league-standings] p", text: I18n.t("standings.no_match")
  end

  test "four players fill a table, the winner reports and the standings follow" do # rubocop:disable Metrics/BlockLength
    as(0) { post league_tables_path(@league) }
    table = @league.league_tables.sole
    as(1) do
      get league_path(@league, tab: "tables")
      assert_select "[data-waiting-table] form[action=?]", join_league_table_path(@league, table)
      assert_select "[data-waiting-table] li:not([data-free-seat])", 1
      assert_select "[data-waiting-table] li[data-free-seat]", 3
      post join_league_table_path(@league, table)
    end
    as(2) { post join_league_table_path(@league, table) }
    as(3) do
      post join_league_table_path(@league, table)
      assert_redirected_to league_path(@league.slug, tab: "mine")
      follow_redirect!
      assert_select "[data-my-table=filled] [data-report-form]"
      assert_select "[data-report=win]"
      assert_select "[data-report=draw]"
      post report_league_table_path(@league, table), params: { result: @players[0].id }
      assert_equal I18n.t("results.not_allowed.invalid_type"), flash[:alert]
      post report_league_table_path(@league, table), params: { result: "win" }
      assert_redirected_to league_path(@league.slug, tab: "played")
    end
    as(1) do
      get league_path(@league, tab: "tables")
      assert_select "[data-go-to-mine]", 0
    end
    as(0) do
      get league_path(@league, tab: "mine")
      assert_select "[data-no-table]"
      get league_path(@league, tab: "played")
      assert_select "[data-correction-open]"
      post correction_league_table_path(@league, table), params: { reason: "" }
      assert_equal I18n.t("leagues.tables.not_allowed.reason_required"), flash[:alert]
      post correction_league_table_path(@league, table), params: { reason: "Player 1 won" }
      follow_redirect!
      assert_select "[data-correction=pending]"
      assert_select "[data-correction-open]", 0
    end
    get league_path(@league, tab: "played")
    assert_select "[data-league-played] [data-winner]", 1

    assert_equal([900, 900, 900, 1300, 1000], @players.map { |player| player.reload.league_score.to_i })
    as(3) do
      get league_path(@league)
      assert_select "[data-league-me] [data-league-rank]", text: "#1"
      assert_select "[data-league-me] [data-league-record]", text: /1W · 0L · 0D/
      assert_select "[data-league-me] [data-league-win-rate]", text: "100%"
    end
    get league_path(@league)
    assert_select "[data-league-me]", 0
    get league_path(@league, tab: "standings")
    assert_select "[data-league-row]:first-child td a", text: @players[3].name
    as(0) do
      get league_path(@league, tab: "tables")
      assert_select "[data-open-table]"
    end
  end

  test "leaving, closing and the refusals show their message" do
    as(0) { post league_tables_path(@league) }
    table = @league.league_tables.sole
    as(1) do
      post join_league_table_path(@league, table)
      post close_league_table_path(@league, table)
      assert_equal I18n.t("leagues.tables.not_allowed.not_opener"), flash[:alert]
      post leave_league_table_path(@league, table)
      assert_equal 1, table.reload.participants.size
    end
    as(0) do
      post league_tables_path(@league)
      assert_equal I18n.t("leagues.tables.not_allowed.busy"), flash[:alert]
      post close_league_table_path(@league, table)
    end
    assert_predicate table.reload, :closed?
  end

  test "asking to cancel needs a reason; the clock starts once" do
    pod = LeagueBuilder.fill_table!(@league, @players.first(4))
    table = pod.league_table
    as(0) do
      post cancel_league_table_path(@league, table), params: { reason: " " }
      assert_equal I18n.t("leagues.tables.not_allowed.reason_required"), flash[:alert]
      post cancel_league_table_path(@league, table), params: { reason: "Two players had to leave" }
      follow_redirect!
      assert_select "[data-cancel-state=pending]"
      post clock_league_table_path(@league, table)
    end
    started = pod.reload.clock_started_at
    assert_not_nil started
    as(1) { post clock_league_table_path(@league, table) }
    assert_equal started, pod.reload.clock_started_at
    as(4) do
      post clock_league_table_path(@league, table)
      assert_equal I18n.t("leagues.tables.not_allowed.not_member"), flash[:alert]
    end
  end

  test "my events shows the table I am at, leading to the league's tables" do
    LeagueBuilder.fill_table!(@league, @players.first(4))
    as(0) do
      get my_events_path
      assert_select "[data-my-league-table] a[href=?]", league_path(@league.slug, tab: "mine")
    end
    as(4) do
      get my_events_path
      get league_path(@league, tab: "mine")
      assert_select "[data-no-table]"
      assert_select "[data-my-league-table]", 0
    end
  end

  test "signing in is required to act" do
    post league_tables_path(@league)

    assert_redirected_to new_session_path
  end

  private

  def as(index)
    post session_path, params: { session: { email_address: @users[index].email_address, password: "password123" } }
    yield
    delete session_path
  end
end
