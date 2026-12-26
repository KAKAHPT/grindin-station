# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    # What a key changes in the public API, and that without one nothing did.
    class KeysTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
      include FeedTournament
      include RateLimitStore

      setup do
        build_feed_tournament
        @organizer = event_organizers(:standard_organizer)
        @organizer.user.update!(handle: "cedh-pt")
        @key = ApiKey.create!(name: "Shop")
        @token = @key.make!
        @seat = seated(@round1, 1).first
        @person = @seat.player.user
        User.update_all(visibility: "private") # rubocop:disable Rails/SkipsModelValidations
        @person.reload
      end

      test "without a key the answer is the one of always: the players' ids, no profile, kept by anyone" do
        get "/api/v1/events/#{@t.slug}/standings"

        assert_response :success
        row = json["standings"].first

        assert_equal %w[commander draws id losses movement name points rank seats winRate wins], row.keys.sort
        assert_includes response.headers["Cache-Control"], "public"
        assert_includes response.headers["Vary"], "Authorization"
      end

      test "with a key the id goes and only a public profile comes" do
        @person.update!(handle: "ana", visibility: "public", country: "PT", team: "Alfa")
        with_key "/api/v1/events/#{@t.slug}/standings"

        assert_response :success
        rows = json["standings"]

        assert(rows.none? { |row| row.key?("id") })
        assert_equal({ "handle" => "ana", "url" => "http://www.example.com/p/ana", "country" => "PT",
                       "team" => "Alfa" },
                     rows.find { |row| row["name"] == @seat.name }["profile"])
        assert_equal(1, rows.count { |row| row["profile"] })
      end

      test "a profile for the participants only, or private, is just a name; closing it stops it at once" do
        @person.update!(handle: "ana", visibility: "public")
        with_key "/api/v1/events/#{@t.slug}/standings"
        etag = response.headers["ETag"]
        %w[participants private].each do |visibility|
          @person.update!(visibility: visibility)
          with_key "/api/v1/events/#{@t.slug}/standings", "If-None-Match" => etag

          assert_response :success
          assert(json["standings"].none? { |row| row["profile"] })
        end
      end

      test "a team left shows at once, on a page asked for again" do
        @person.update!(handle: "ana", visibility: "public")
        @person.update_column(:team, "Alfa") # rubocop:disable Rails/SkipsModelValidations -- as TeamMembership does
        league = League.create!(name: "League", event_organizer: @organizer, start_time: 1.day.ago,
                                end_time: 10.days.from_now, state: "play", maximum_participants: 16)
        league.event_participants.create!(player: @seat.player, accepted_terms: true)
        ["events/#{@t.slug}/standings", "leagues/#{league.slug}/live"].each do |path|
          @person.update_column(:team, "Alfa") # rubocop:disable Rails/SkipsModelValidations
          with_key "/api/v1/#{path}"

          assert_includes response.body, "Alfa"
          assert_nil response.headers["Last-Modified"]
          @person.update_column(:team, nil) # rubocop:disable Rails/SkipsModelValidations
          with_key "/api/v1/#{path}", "If-None-Match" => response.headers["ETag"]

          assert_response :success
          assert_not_includes response.body, "Alfa"
        end
      end

      test "the team only while teams are on" do
        @person.update!(handle: "ana", visibility: "public", team: "Alfa")
        without(:teams) { with_key "/api/v1/events/#{@t.slug}/standings" }

        assert(json["standings"].filter_map { |row| row["profile"] }.none? { |profile| profile.key?("team") })
      end

      test "an answer to a key is nobody else's, a 304 too, and is not the keyless one" do
        get "/api/v1/events/#{@t.slug}/standings"
        keyless = response.headers["ETag"]
        with_key "/api/v1/events/#{@t.slug}/standings", "If-None-Match" => keyless

        assert_response :success
        assert_private
        with_key "/api/v1/events/#{@t.slug}/standings", "If-None-Match" => response.headers["ETag"]

        assert_response :not_modified
        assert_private
      end

      test "a wrong, ended or taken away key is refused, and not kept" do
        get "/api/v1/events/#{@t.slug}/info", headers: { "Authorization" => "Bearer gs_#{'x' * 32}" }

        assert_refused
        @key.update!(ends_on: 1.day.ago)
        with_key "/api/v1/events/#{@t.slug}/info"

        assert_refused
        @key.update!(ends_on: nil)
        @key.take!
        with_key "/api/v1/events/#{@t.slug}/info"

        assert_refused
      end

      test "any other Authorization is as good as none, as before" do
        ["Bearer #{'a' * 64}", "Basic Z3JpbmRpbjp4", "gs_#{'x' * 32}"].each do |header|
          get "/api/v1/events/#{@t.slug}/standings", headers: { "Authorization" => header }

          assert_response :success
          assert json["standings"].first["id"]
        end
      end

      test "a key inside a web page is refused: any visitor could copy it" do
        with_key "/api/v1/events/#{@t.slug}/info", "Origin" => "https://shop.example"

        assert_response :forbidden
        assert_equal "server_only", json["error"]
        get "/api/v1/events/#{@t.slug}/info", headers: { "Origin" => "https://shop.example" }

        assert_response :success
      end

      test "each use counts, a 304 too; a refused one does not" do
        with_key "/api/v1/events/#{@t.slug}/info"
        with_key "/api/v1/events/#{@t.slug}/info", "If-None-Match" => response.headers["ETag"]
        with_key "/api/v1/events/nothing/info"

        assert_equal 3, ApiKeyUse.where(api_key: @key).sum(:count)
        @key.update!(ends_on: 1.day.ago)
        with_key "/api/v1/events/#{@t.slug}/info"

        assert_equal 3, ApiKeyUse.where(api_key: @key).sum(:count)
      end

      test "with the module off a key opens nothing new and the addresses of always go on" do
        without(:api) do
          with_key "/api/v1/events/#{@t.slug}/standings"

          assert_response :success
          assert json["standings"].first["id"]
          ["organizers/cedh-pt/circuits", "circuits/#{SecureRandom.uuid}/standings", "players/ana"].each do |path|
            with_key "/api/v1/#{path}"

            assert_response :not_found
          end
        end
      end

      test "a league, game by game, without the players' ids" do
        league = League.create!(name: "League", event_organizer: @organizer, start_time: 1.day.ago,
                                end_time: 10.days.from_now, state: "play", maximum_participants: 16)
        with_key "/api/v1/leagues/#{league.slug}/live"

        assert_response :success
        assert_private
        league.event_participants.create!(player: @seat.player, accepted_terms: true)
        with_key "/api/v1/leagues/#{league.slug}/live"

        assert_equal [false, true], [json["players"].first.key?("id"), json["players"].first.key?("profile")]
        get "/api/v1/leagues/#{league.slug}/live"

        assert_equal @seat.player_id, json["players"].first["id"]
      end

      test "past events are asked for with a key: over ones, newest first, never hidden nor unlisted" do
        old = past_event("Old", 40)
        newer = past_event("Newer", 20)
        past_event("Quiet", 10, unlisted: true)
        past_event("Off", 9, hidden_by_admin: true)
        past_event("Called off", 8, state: "canceled")
        with_key "/api/v1/organizers/cedh-pt/events?past=1"

        assert_response :success
        assert_equal(["finished-tournament", newer.slug, old.slug], json["events"].pluck("slug"))
        with_key "/api/v1/organizers/cedh-pt/events?past=1&page=2"

        assert_empty json["events"]
        get "/api/v1/organizers/cedh-pt/events?past=1"

        assert_equal "key_needed", json["error"]
        assert_response :unauthorized
      end

      test "an organizer's circuits and one's standings, only with a key" do
        circuit = Circuit.create!(name: "Tour", event_organizer: @organizer, starts_on: Date.new(2026, 1, 10),
                                  ends_on: Date.new(2026, 12, 20))
        @t.update_columns(circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations
        circuit.circuit_standings.create!(player: @seat.player, points: 1200, events_count: 4, events_counted: 3,
                                          best_result: 1000, tiebreak: [1])
        @person.update!(visibility: "public", handle: "ana")
        with_key "/api/v1/organizers/cedh-pt/circuits"

        assert_equal([{ "id" => circuit.id, "name" => "Tour", "url" => "http://www.example.com/circuits/#{circuit.id}",
                        "season" => "2026", "starts_on" => "2026-01-10", "ends_on" => "2026-12-20", "events" => 1 }],
                     json["circuits"].select { |row| row["name"] == "Tour" })
        with_key "/api/v1/circuits/#{circuit.id}/standings"

        assert_equal "Tour", json["name"]
        assert_equal([@t.slug], json["events"].pluck("slug"))
        assert_equal([{ "rank" => 1, "name" => @person.display_name, "points" => 1200, "events" => 4, "counted" => 3,
                        "best" => 1000 }], json["standings"].map { |row| row.except("profile") })
        assert_equal "ana", json["standings"].first["profile"]["handle"]
        get "/api/v1/circuits/#{circuit.id}/standings"

        assert_equal "key_needed", json["error"]
      end

      test "no circuit of an organizer off the site or suspended, nor with circuits off" do
        circuit = Circuit.create!(name: "Tour", event_organizer: @organizer)
        paths = ["/api/v1/circuits/#{circuit.id}/standings", "/api/v1/organizers/cedh-pt/circuits"]
        without(:circuits) { paths.each { |path| with_key(path) && assert_response(:not_found) } }
        @organizer.update!(hidden_by_admin: true)
        with_key paths.first

        assert_response :not_found
        with_key paths.last

        assert_empty json["circuits"]
        @organizer.update!(hidden_by_admin: false, suspended_at: Time.current)
        paths.each { |path| with_key(path) && assert_response(:not_found) }
      end

      test "a public profile's results: the commander only where the event shows it, never a decklist" do
        @t.update_columns(state: Tournament.states["finished"], show_commanders_in_standings: true) # rubocop:disable Rails/SkipsModelValidations
        @seat.update_columns(commander: "Kinnan", decklist: "https://moxfield.com/decks/x", final_position: 2) # rubocop:disable Rails/SkipsModelValidations
        @person.update!(visibility: "public", handle: "ana", country: "PT")
        with_key "/api/v1/players/ana"

        assert_response :success
        assert_private
        result = json["results"].first

        assert_equal %w[country handle team url], json["profile"].keys.sort
        assert_equal [@t.name, "http://www.example.com/t/#{@t.slug}", 2, 16, "Kinnan"],
                     result.values_at("name", "url", "place", "players", "commander")
        assert_equal %w[commander draws kind losses madeCut name place players start url wins], result.keys.sort
        assert_not_includes response.body, "moxfield"
        @t.update_columns(show_commanders_in_standings: false) # rubocop:disable Rails/SkipsModelValidations
        with_key "/api/v1/players/ana"

        assert_nil json["results"].first["commander"]
      end

      test "results switched off are not given; a profile that is not public is not there" do
        @person.update!(visibility: "public", handle: "ana", show_results: false)
        with_key "/api/v1/players/ana"

        assert_nil json["results"]
        assert_response :success
        @person.update!(visibility: "participants")
        with_key "/api/v1/players/ana"

        assert_response :not_found
        get "/api/v1/players/ana"

        assert_response :unauthorized
      end

      test "the limit is each key's own; invented keys share their address's" do
        with_memory_rate_limit_store do
          120.times do |i|
            get "/api/v1/events/x/info", headers: { "Authorization" => "Bearer gs_#{i.to_s.rjust(32, 'a')}" }
          end

          assert_response :unauthorized
          get "/api/v1/events/x/info", headers: { "Authorization" => "Bearer gs_#{'z' * 32}" }

          assert_response :too_many_requests
          with_key "/api/v1/events/#{@t.slug}/info"

          assert_response :success
        end
      end

      private

      def json = response.parsed_body

      def with_key(path, headers = {}) = get(path, headers: { "Authorization" => "Bearer #{@token}", **headers })

      def assert_private
        assert_includes response.headers["Cache-Control"], "private"
        assert_not_includes response.headers["Cache-Control"], "public"
        assert_includes response.headers["Vary"], "Authorization"
      end

      def assert_refused
        assert_response :unauthorized
        assert_equal "invalid_key", json["error"]
        assert_equal "no-store", response.headers["Cache-Control"]
      end

      def without(name)
        Features.settings = Features.settings.merge(name => false)
        yield
      ensure
        Features.settings = nil
      end

      def past_event(name, days, state: "finished", **attributes)
        Tournament.create!(name: name, event_organizer: @organizer, start_time: days.days.ago,
                           end_time: (days - 1).days.ago,
                           address: "Rua 1, Porto", maximum_participants: 16)
          .tap { |event| event.update_columns(state: Tournament.states[state], **attributes) } # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end
end
