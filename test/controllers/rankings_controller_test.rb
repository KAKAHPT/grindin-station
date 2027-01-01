# frozen_string_literal: true

require "test_helper"
require_relative "../support/rankings_fixture"

class RankingsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include RankingsFixture

  setup { build_rankings_world }

  # The title, one line, the tabs beside the search, plain lines.
  test "the points tab: the line, tabs, rows and the topbar link" do
    get rankings_path(tab: "points")

    assert_response :success
    assert_select "h1", text: "Ranking Points cEDH"
    assert_select "header[data-list-header]", 0
    assert_select "form[data-filter-bar][data-filter-fold] [data-filter-fold-toggle]"
    assert_equal ["Elo", "Points", "Teams"], css_select("[data-rankings-tabs] a").map(&:text)
    assert_select "[data-rankings-tabs] a.on[href=?]", rankings_path(tab: "points")
    assert_select "header a.on[href=?]", rankings_path(tab: "points"), text: "Ranking Points"
    assert_select "[data-filter-chips]", 0
    assert_select "[data-rankings-line]", text: "4 players in 2 events"
    assert_select "tr[data-player]", 4
    assert_select "tr[data-player]:first-child" do
      assert_select "a[href=?]", profile_path("ana"), text: "Ana Carvalho"
      assert_select "[data-player-team]", text: "Porto Grinders"
      assert_select "td.rk-pos", text: "1"
      assert_select "[data-value]", text: "26"
    end
  end

  test "the filter bar: search, season links, selects that submit on change, the tab and the count" do
    get rankings_path(tab: "points")
    assert_select "form[data-filter-bar][method=get][action=?]", rankings_path do
      assert_select "input[name=q]"
      assert_select "a.seg-on[href=?]", rankings_path(season: @this_year, tab: "points"), text: @this_year.to_s
      assert_select "a", text: "All time"
      assert_select "select[name=country][data-action='change->submit-on-change#submit'] option[value=ES]",
                    text: "Spain"
      assert_select "select[name=organizer] option[value=lisboa-cedh]", text: "Lisboa cEDH"
      assert_select "select[name=play] option", 7 # cEDH and the 1v1 formats
      assert_select "select[name=play] option:first-child[selected][value=multiplayer]", text: "cEDH"
      assert_select "select[name=play] option[value=bracket_3]", 0
      assert_select "select[name=play] optgroup[label='1v1'] option[value=legacy]", text: "Legacy"
      assert_select "select[name=team] option", text: "Porto Grinders"
      assert_select "input[type=hidden][name=tab][value=points]"
      assert_select "[data-filter-count]", text: "4 players"
    end
  end

  test "active filters show as chips with a remove link and Clear all" do
    get rankings_path(tab: "points", country: "ES", organizer: "organizer-user", q: "carl")

    assert_select "[data-filter-chips]" do
      assert_select "[data-chip]", 3
      assert_select "[data-chip] a[href=?]", rankings_path(tab: "points", organizer: "organizer-user", q: "carl")
      assert_select "a[data-clear-all][href=?]", rankings_path(tab: "points")
    end
    assert_select "tr[data-player]", 1
    assert_select "select[name=country] option[selected][value=ES]"
  end

  test "20 rows then Show all, all=1 shows every row" do
    crowd = TournamentBuilder.build(players: 24, organizer: @standard, state: :finished)
    crowd.update_columns(start_time: Time.zone.local(@this_year, 7, 1)) # rubocop:disable Rails/SkipsModelValidations
    Rankings::Rebuild.call

    get rankings_path

    assert_select "tr[data-player]", 20
    assert_select "a[data-show-all][href=?]", rankings_path(all: 1), text: "Show all 28"

    get rankings_path(all: 1)

    assert_select "tr[data-player]", 28
    assert_select "a[data-show-all]", 0
  end

  test "segment links keep only the bar's params" do
    get rankings_path(tab: "points", country: "ES", page: 3, utm_source: "x", all: 1)

    assert_select "a[href=?]", rankings_path(country: "ES", tab: "points", season: "all"), text: "All time"
  end

  test "the current year with no data yet shows the empty state" do
    travel_to Time.zone.local(@this_year + 1, 2, 1) do
      get rankings_path

      assert_select "a.seg-on", text: (@this_year + 1).to_s
      assert_select "tr[data-player]", 0
      assert_select "[data-empty-note]", text: "No players match."
      assert_select "[data-rankings-line]", text: "0 players in 0 tournaments"
    end
  end

  test "every tab has the same three columns" do
    { "elo" => %w[Player Elo], "points" => %w[Player Points], "teams" => %w[Team Points] }.each do |tab, heads|
      get rankings_path(tab: tab)

      assert_equal ["Rank", *heads], css_select(".rk-list th").map(&:text)
      assert_select "[data-how=#{tab}]"
    end
  end

  test "the Elo page speaks of tournaments only, in the line under the title and in the explanation" do
    %w[en pt es].each do |locale|
      get rankings_path(tab: "elo", locale: locale)
      word = I18n.t("rankings.count_tournaments", count: 2, locale: locale)
      assert_select "[data-rankings-line]", text: /#{word}/
      assert_match(/liga|league/i, css_select("[data-how=elo]").text)
    end
  end

  # The rating help explains cEDH pods only; 1v1 and the other formats are not on yet.
  test "the rating help does not describe 1v1 or other formats" do
    get rankings_path(tab: "elo")

    help = css_select("[data-how=elo]").text
    assert_includes help, I18n.t("rankings.how.elo.pods")
    assert_no_match(/1v1|Legacy|Modern/, help)
  end

  test "every table opens on cEDH and says so, with no All formats option" do
    %w[elo points teams].each do |tab|
      get rankings_path(tab: tab)
      assert_select "h1 [data-rankings-format]", text: "cEDH"
      assert_select "title", text: /· cEDH/
      assert_select "select[name=play] option[selected]", count: 1, text: "cEDH"
    end
    get rankings_path(tab: "elo")

    assert_select "select[name=play] option[value='']", 0
    assert_select "select[name=play] option[selected][value=multiplayer]"
    assert_select "[data-chip]", 0
    assert_select "a[data-clear-all]", count: 0
    assert_select "[data-rankings-line]", text: /\A4 players/
  end

  test "a leaderboard that is off is cEDH's for everybody but an admin, who is told so" do
    get rankings_path(play: "casual")
    assert_select "h1 [data-rankings-format]", text: "cEDH"
    assert_select "[data-rankings-hidden]", 0

    @bruno.update_columns(admin: true) # rubocop:disable Rails/SkipsModelValidations
    sign_in(@bruno)
    get rankings_path(play: "casual")
    assert_select "h1 [data-rankings-format]", text: "Casual"
    assert_select "[data-rankings-hidden]", text: "Only admins see this leaderboard."

    FormatCounts.set!(:leaderboards, "casual", true)
    get rankings_path(play: "casual")
    assert_select "[data-rankings-hidden]", 0
    delete session_path
    get rankings_path(play: "casual")
    assert_select "h1 [data-rankings-format]", text: "Casual"
  end

  test "each format's leaderboard has its own address for search engines" do
    get rankings_path(tab: "elo", play: "legacy", country: "ES")
    assert_select "link[rel=canonical][href$=?]", "/rankings?play=legacy&tab=elo"
    get rankings_path(tab: "elo", play: "casual")
    assert_select "link[rel=canonical][href$=?]", "/rankings?tab=elo"
  end

  test "?tab=elo&play=legacy lists the Legacy ratings; the chip's ✕ goes back to multiplayer" do
    get rankings_path(tab: "elo", play: "legacy")

    assert_select "tr[data-player]", 2
    assert_select "tr[data-player]:first-child", text: /Carla Costa/ do
      assert_select "[data-value]", text: "1516"
    end
    assert_select "[data-chip]", text: /Format\s+Legacy/
    assert_select "[data-chip] a[href=?]", rankings_path(tab: "elo")
    assert_select "[data-rankings-line]", text: /\A2 players/
    assert_select "[data-filter-count]", text: "2 players"
  end

  test "/rankings?play=modern narrows the points to Modern" do
    get rankings_path(play: "modern", season: "all")

    assert_select "tr[data-player]", 2
    assert_select "tr[data-player]:first-child", text: /Diogo Pereira/
    assert_select "[data-chip]", text: /Format\s+Modern/
  end

  test "the teams tab lists the teams" do
    get rankings_path(tab: "teams", season: "all")

    assert_response :success
    assert_select "tr[data-team-row]", 2
    assert_select "tr[data-team-row]:first-child", text: /Porto Grinders/ do
      assert_select "[data-value]", text: "129"
    end
    assert_select "[data-filter-count]", text: "2 teams"
  end

  test "a team's name opens its page; the name of no team today stays text" do
    team = Team.create!(name: "Porto Grinders", owner: @ana)
    get rankings_path(tab: "teams", season: "all")
    assert_select "tr[data-team-row] a", 1
    assert_select "tr[data-team-row]:first-child a[href=?]", team_path(team), text: "Porto Grinders"
    assert_select "tr[data-team-row]:last-child", text: /Madrid Mana/
  end

  test "a hidden profile shows the name without a link or handle" do
    @diogo.update!(visibility: "private")

    get rankings_path

    row = css_select("tr[data-player]").find { |tr| tr.text.include?("Diogo Pereira") }
    assert_empty row.css("a")
    assert_not_includes response.body, "@diogo"
  end

  test "a participants-only profile links for a player who shared an event" do
    @diogo.update!(visibility: "participants")
    sign_in(@ana)

    get rankings_path

    assert_select "a[href=?]", profile_path("diogo")
  end

  test "each tab has one way to its explanation, with the short and the detailed version" do
    %w[points elo teams].each do |tab|
      get rankings_path(tab: tab)

      assert_select "[data-controller=dialog] button[data-action='dialog#open']", count: 1,
                                                                                  text: "How is it calculated?"
      assert_select "dialog[data-how=#{tab}]" do
        assert_select "[data-short]"
        assert_select "[data-detailed]"
        assert_select "button[data-action='dialog#close']"
      end
    end
  end

  test "renders in pt and es" do
    get rankings_path(locale: "pt")
    assert_select "h1", text: "Elo Leaderboard cEDH"
    get rankings_path(locale: "es", tab: "elo")
    assert_response :success
  end

  test "each tab runs in at most 11 queries" do
    %w[points elo teams].each do |tab|
      count = count_queries { get rankings_path(tab: tab) }
      assert_response :success
      assert_operator count, :<=, 11, "#{tab} ran #{count} queries"
    end
  end

  test "a signed-in viewer on the leaderboard runs in at most 18 queries" do
    sign_in(@bruno)

    count = count_queries { get rankings_path(tab: "elo") }

    assert_response :success
    assert_select "[data-rankings-me]", 1
    # Two of them look for the viewer's own picture, shown beside their name in the top bar.
    assert_operator count, :<=, 18, "signed-in elo ran #{count} queries"
  end

  # A signed-in listed player has their own line over the list, in its columns; nobody else's, and none when they are
  # not listed or not signed in.
  test "the viewer's own line, and how far they are from the average" do
    get rankings_path(tab: "points")
    assert_select "[data-rankings-me], .rk-own", 0

    sign_in(@ana)
    get rankings_path(tab: "points")
    assert_select "[data-rankings-me]", text: /Ana Carvalho/ do
      assert_select "[data-me-place]", text: "1"
      assert_select "[data-me-top]", text: "Top 25%"
      assert_select "[data-me-value]", text: "26"
    end
    assert_select "tr.rk-own", count: 1, text: /Ana Carvalho/
    assert_equal [["players", "4"], ["events", "2"], ["average_points", "7"], ["you_above", "19"]], figures

    get rankings_path(tab: "points", country: "ES")
    assert_select "[data-rankings-me], tr.rk-own", 0
    assert_equal %w[players events average_points], figures.map(&:first)
  end

  test "the viewer's Elo beside the average, and the average alone for a visitor" do
    get rankings_path
    assert_equal [["players", "4"], ["tournaments", "2"], ["average_elo", "1500"]], figures

    sign_in(@ana)
    get rankings_path
    rating = EloRating.find_by!(player: @ana.player, season: @this_year, play: "multiplayer").rating.round
    assert_select "[data-me-value]", text: rating.to_s
    assert_equal ["you_above", (rating - 1500).to_s], figures.last
    assert_select "[data-rankings-line]", text: "4 players in 2 tournaments"
  end

  test "on the average there is nothing to say about the distance" do
    EloRating.update_all(rating: 1500) # rubocop:disable Rails/SkipsModelValidations
    sign_in(@ana)
    get rankings_path
    assert_equal %w[players tournaments average_elo], figures.map(&:first)
  end

  test "in the second half the line has no share" do
    last = Rankings::Board.new({}).elo.last
    sign_in(last.user)
    get rankings_path
    assert_select "[data-me-place]", text: "4"
    assert_select "[data-me-top]", text: ""
    assert_equal ["you_below", (1500 - last.rating).to_s], figures.last
  end

  test "among the teams the viewer's line is their team's" do
    sign_in(@bruno)
    get rankings_path(tab: "teams", season: "all")
    assert_select "[data-rankings-me]", text: /Porto Grinders/
    assert_select "tr.rk-own[data-team-row]", count: 1, text: /Porto Grinders/
    assert_equal %w[teams events average_points team_above], figures.map(&:first)

    delete session_path
    sign_in(@diogo)
    get rankings_path(tab: "teams", season: "all")
    assert_select "[data-rankings-me], tr.rk-own", 0
  end

  test "the places moved with the latest event, said in words too" do
    3.times do |index|
      event = rankings_event([@ana, @bruno, @carla, @diogo], winner: @bruno, organizer: @standard, year: @this_year)
      event.update_columns(start_time: Time.zone.local(@this_year, 7, index + 1)) # rubocop:disable Rails/SkipsModelValidations
    end
    Rankings::Rebuild.call
    get rankings_path(tab: "points")

    assert_select "tr[data-player]:first-child", text: /Bruno Silva/ do
      assert_select ".rk-up[data-move='1'] .sr-only", text: "1 place up after the latest games"
    end
    assert_select "tr[data-player]:nth-child(2) .rk-down[data-move='-1'] .sr-only",
                  text: "1 place down after the latest games"
    assert_select "[data-move]", 2
  end

  test "under ten games one comes last, under a line that says so" do
    get rankings_path
    assert_select "[data-under-ten]", 0 # everybody is: the line would say nothing

    EloRating.find_by!(player: @carla.player, season: @this_year, play: "multiplayer").update_columns(games: 10) # rubocop:disable Rails/SkipsModelValidations
    get rankings_path
    assert_select "tr[data-player]:first-child", text: /Carla Costa/
    assert_select "tr[data-player]:first-child + tr[data-under-ten]", text: "Under 10 games"
    assert_select "[data-under-ten]", 1
  end

  test "the Elo leaderboard is the first tab and the default" do
    get rankings_path

    assert_select "[data-rankings-tabs] a:first-child.on[href=?]", rankings_path(tab: "elo")
  end

  test "a visible player's picture, initials for the others" do
    [@ana, @diogo].each do |user|
      user.avatar.attach(io: file_fixture("cover1.jpg").open, filename: "a.jpg", content_type: "image/jpeg")
    end
    @diogo.update!(visibility: "private")
    get rankings_path

    assert_select "tr[data-player] img.rk-pic", 1
    assert_select "tr[data-player] span.rk-pic", text: "DP"
  end

  private

  def figures = css_select("[data-rankings-figures] dd").map { |one| [one["data-figure"], one.text] }

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  # Cached hits count too: the query cache outlives a request in integration tests.
  def count_queries(&block)
    count = 0
    counter =
      lambda do |_name, _start, _finish, _id, payload|
        count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION])
      end
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end
end
