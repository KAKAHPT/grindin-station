# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class LeaguesControllerTest < ActionDispatch::IntegrationTest
      setup do
        @organizer = event_organizers(:standard_organizer)
        @league = LeagueBuilder.build(players: 5, organizer: @organizer, wager_percentage: 7, min_games_for_cut: 0,
                                      top_cut_size: 4)
        @players = @league.event_participants.order(:created_at).to_a
      end

      test "standings, rules and every game in the order it counted, as public cached JSON" do
        play(@players.first(4), winner: @players[1])
        play(@players.last(4), winner: nil)
        body = live

        assert_response :success
        assert_equal %w[max-age=30 public], response.headers["Cache-Control"].split(", ").sort
        assert_nil response.headers["Set-Cookie"]
        assert_equal [@league.slug, "http://www.example.com/leagues/#{@league.slug}", "play"],
                     body.values_at("tid", "url", "state")
        assert_equal [1000, 7.0, "split", 0, 4],
                     body.values_at("startingPoints", "wagerPercentage", "drawRule", "minGames", "topCut")
        assert_equal @league.start_time.to_i, body["starts_at"]

        first = body["players"].first
        assert_equal [@players[1].player_id, @players[1].name, 1], first.values_at("id", "name", "rank")
        assert_equal [2, 1, 1, 0], first.values_at("played", "won", "drawn", "lost")
        assert_equal @players[1].reload.league_score.to_i, first["points"]

        won, drawn = body["games"]
        assert_equal 0, won["winner"]
        assert_nil drawn["winner"]
        assert_operator won["end"], :<, drawn["end"]
        seated = LeagueGameRound.find_by!(event: @league, number: won["game"]).pods.sole.seatings.sort_by(&:order)
        assert_equal(seated.map { |seating| seating.event_participant.player_id },
                     won["seats"].map { |place| body["players"][place]["id"] })
      end

      test "a table without a result is being played, not a game; a cancelled one is neither" do
        table = Leagues::Tables::Open.call(league: @league, participant: @players[0])
        @players[1..3].each { |participant| Leagues::Tables::Join.call(table: table, participant: participant) }
        body = live
        assert_equal 1, body["playing"].size
        assert_empty body["games"]
        assert_empty body["players"].pluck("played").uniq - [0]

        Leagues::Tables::DecideCancel.void(table: table.reload, by: @organizer.user, reason: "Never played")
        assert_empty live["playing"]
      end

      test "the cut's tables carry their winner once over and never count as league games" do
        play(@players.first(4), winner: @players[0])
        Leagues::Lifecycle.close(@league, by: @organizer.user)
        Leagues::Lifecycle.make_cut(@league.reload, by: @organizer.user)
        final = @league.rounds.find_by!(type: "LeagueCutRound")
        table = live["cut"].sole["tables"].sole
        assert_equal ["Active", nil, 4], [table["status"], table["winner"], table["players"].size]

        champion = final.pods.sole.seatings.max_by(&:order).event_participant
        Results::Apply.call(pod: final.pods.sole, type: "Win", winner: champion)
        final.update!(finished_at: Time.current)
        body = live

        assert_equal "finished", body["state"]
        assert_equal "Top 4", body["cut"].sole["round"]
        table = body["cut"].sole["tables"].sole
        assert_equal "Completed", table["status"]
        assert_equal champion.player_id, body["players"][table["winner"]]["id"]
        assert_equal 1, body["games"].size
        assert_equal 1, body["players"].pluck("played").max
      end

      test "a repeated request is a 304 until a game ends" do
        live
        etag = response.headers["ETag"]
        get path, headers: { "If-None-Match" => etag }
        assert_response :not_modified

        travel 1.minute
        play(@players.first(4), winner: @players[0])
        get path, headers: { "If-None-Match" => etag }
        assert_response :success
      end

      test "hidden standings list nobody and no game before the end" do
        play(@players.first(4), winner: @players[0])
        @league.update_columns(hide_standings_until_finished: true) # rubocop:disable Rails/SkipsModelValidations

        assert_equal([[], [], []], live.values_at("players", "games", "cut"))
      end

      test "drafts, canceled leagues, tournaments and unknown links are a JSON 404" do
        %w[draft canceled].each do |state|
          @league.update_columns(state: League.states[state]) # rubocop:disable Rails/SkipsModelValidations
          assert_equal({ "error" => "not_found" }, live)
          assert_response :not_found
        end
        tournament = TournamentBuilder.build(players: 0, organizer: @organizer)
        [tournament.slug, "no-such-league"].each do |slug|
          get "/api/v1/leagues/#{slug}/live"
          assert_response :not_found
        end
      end

      private

      def path = "/api/v1/leagues/#{@league.slug}/live"

      def live
        get path
        response.parsed_body
      end

      def play(players, winner:)
        pod = LeagueBuilder.fill_table!(@league, players)
        if winner then Results::Apply.call(pod: pod, type: "Win", winner: winner)
        else Results::Apply.call(pod: pod, type: "Draw")
        end
        travel 1.minute
      end
    end
  end
end
