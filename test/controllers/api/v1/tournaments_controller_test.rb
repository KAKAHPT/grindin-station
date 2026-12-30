# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    # GET /api/v1/tournaments: every finished cEDH tournament, for sites of statistics (EDHTop16), only with a key.
    class TournamentsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
      include FinishedTournament

      setup do
        # The fixtures' own finished tournament has no player: nothing to tell.
        @t = finished_tournament
        @token = ApiKey.create!(name: "Stats").make!
      end

      test "a tournament: its name, its link, the cut and the final standings" do
        ask

        assert_response :success
        assert_equal [1, 1, [@t.id]], [json["page"], json["pages"], json["tournaments"].pluck("id")]
        row = json["tournaments"].first

        assert_equal %w[id name rounds standings starts_at topCut updated url], row.keys.sort
        assert_equal [@t.name, "http://www.example.com/t/#{@t.slug}", 4], row.values_at("name", "url", "topCut")
        assert_equal @t.start_time.utc.iso8601, row["starts_at"]
        assert_equal final_order.map(&:name), row["standings"].pluck("name")
        assert_equal (1..16).to_a, row["standings"].pluck("rank")
        assert_equal %w[commander decklist draws losses name player rank wins], row["standings"].first.keys.sort
      end

      test "the rounds: each table's seats in order and its result, players by their id" do
        ask
        swiss, final = json["tournaments"].first["rounds"]
        ids = json["tournaments"].first["standings"].to_h { |player| [player["name"], player["player"]] }

        assert_equal([["1", "swiss"], ["Top 4", "cut"]], [swiss, final].map do |round|
          round.values_at("round", "stage")
        end)
        assert_equal [1, 2, 3, 4], swiss["pods"].pluck("table")
        first =
          @t.rounds.find_by!(number: 1).pods.find_by!(number: 1).seatings
            .map { |seat| ids[seat.event_participant.name] }

        assert_equal((1..4).zip(first), swiss["pods"].first["seats"].map { |seat| seat.values_at("seat", "player") })
        assert_equal ["Win", first.first], swiss["pods"].first.values_at("result", "winner")
        assert_equal ["Draw", nil], swiss["pods"].third.values_at("result", "winner")
        assert_equal ["Win", json["tournaments"].first["standings"].first["player"]],
                     final["pods"].first.values_at("result", "winner")
        assert_empty swiss["byes"]
      end

      test "a bye is named, and a table nobody won says so" do
        round = @t.rounds.find_by!(number: 1)
        pod = round.pods.find_by!(number: 3)
        round.results.where(event_participant: pod.event_participants).update_all(type: "Penalty") # rubocop:disable Rails/SkipsModelValidations
        gone = round.pods.find_by!(number: 2).seatings.last
        gone.destroy!
        round.results.find_by!(event_participant: gone.event_participant).update_columns(type: "Advance") # rubocop:disable Rails/SkipsModelValidations
        ask
        swiss = json["tournaments"].first["rounds"].first

        assert_equal ["None", nil], swiss["pods"].third.values_at("result", "winner")
        assert_equal [id_of(gone.event_participant)], swiss["byes"]
        assert_equal 3, swiss["pods"].second["seats"].size
      end

      test "without a cut the cut is 0, whatever the settings said" do
        plain = finished_tournament(cut: 0, top_cut_size: 16)
        ask

        assert_equal 0, json["tournaments"].find { |row| row["id"] == plain.id }["topCut"]
      end

      test "the commander always, the decklist only of who shows it after the event, and never the cards" do
        shown, hidden = final_order.first(2)
        [shown, hidden].each do |entry|
          entry.update_columns(commander: "Kinnan, Bonder Prodigy", decklist: "https://moxfield.com/decks/#{entry.id}", # rubocop:disable Rails/SkipsModelValidations
                               deck_snapshot: { "commanders" => ["Kinnan"], "mainboard" => ["Sol Ring"] })
        end
        hidden.player.user.update!(share_decklists: false)
        ask
        first, second, third = json["tournaments"].first["standings"]

        assert_equal ["Kinnan, Bonder Prodigy", "https://moxfield.com/decks/#{shown.id}"],
                     first.values_at("commander", "decklist")
        assert_equal ["Kinnan, Bonder Prodigy", nil], second.values_at("commander", "decklist")
        assert_equal [nil, nil], third.values_at("commander", "decklist")
        assert_not_includes response.body, "Sol Ring"
      end

      test "a public player has one id in every tournament, whatever the name or the @ become" do
        entry = final_order.first
        user = entry.player.user
        other = finished_tournament
        other.event_participants.order(:final_position).first.update_columns(player_id: entry.player_id) # rubocop:disable Rails/SkipsModelValidations
        ask
        before = json["tournaments"].map { |row| row["standings"].first["player"] }

        assert_equal 1, before.uniq.size
        user.update!(name: "Another Name", handle: "another-handle")
        ask

        assert_equal(before, json["tournaments"].map { |row| row["standings"].first["player"] })
        assert_no_match(/#{entry.player_id}|#{entry.player.key}|#{entry.id}/, response.body)
      end

      test "any other player has an id of that tournament only" do
        entry = final_order.first
        open_id = id_of(entry)
        other = finished_tournament
        other.event_participants.order(:final_position).first.update_columns(player_id: entry.player_id) # rubocop:disable Rails/SkipsModelValidations
        %w[participants private].each do |visibility|
          entry.player.user.update!(visibility: visibility)
          ask
          ids = json["tournaments"].map { |row| row["standings"].first["player"] }

          assert_equal 2, ids.uniq.size
          assert_not_includes ids, open_id
        end
      end

      test "a removed account keeps nothing of its earlier id" do
        entry = final_order.first
        before = id_of(entry)
        Accounts::Anonymize.call(user: entry.player.user)

        assert_not_equal before, id_of(entry)
        assert_equal "Removed player", json["tournaments"].first["standings"].first["name"]
      end

      test "the event's own way to name its players" do
        entry = final_order.first
        entry.player.user.identities.create!(provider: "discord", uid: "1", name: "kakah")
        @t.update_columns(player_names: "discord") # rubocop:disable Rails/SkipsModelValidations
        ask

        assert_equal "kakah", json["tournaments"].first["standings"].first["name"]
      end

      test "only finished cEDH tournaments anyone can see" do
        %i[unlisted hidden_by_admin].each { |off| finished_tournament(off => true) }
        TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
        TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :canceled)
        finished_tournament.update_columns(format: "one_v_one") # rubocop:disable Rails/SkipsModelValidations
        finished_tournament.update!(game_format: "casual")
        ask

        assert_equal [@t.id], json["tournaments"].pluck("id")
      end

      test "since: what finished or changed from then on, the latest change first" do
        old = finished_tournament
        age(old, 5.days.ago)
        age(@t, 2.days.ago)
        ask

        assert_equal [@t.id, old.id], json["tournaments"].pluck("id")
        moment = 60.hours.ago
        [moment.to_i, moment.utc.iso8601, moment.to_date.iso8601].each do |since|
          ask since: since

          assert_equal [@t.id], json["tournaments"].pluck("id"), since.to_s
        end
        assert_equal @t.reload.updated_at.utc.iso8601, json["tournaments"].first["updated"]
        ask since: json["tournaments"].first["updated"]

        assert_equal [@t.id], json["tournaments"].pluck("id")
        ask since: 1.day.ago.to_i

        assert_equal [0, []], json.values_at("pages", "tournaments")
      end

      test "what changes afterwards brings the tournament back: a decklist hidden, a result corrected" do
        age(@t, 3.days.ago)
        final_order.first.player.user.update!(share_decklists: false)

        assert_back
        age(@t, 3.days.ago)
        pod = @t.rounds.find_by!(number: 1).pods.find_by!(number: 1)
        Results::Apply.call(pod: pod, type: "Win", winner: pod.seatings.second.event_participant)

        assert_back
        table = json["tournaments"].first["rounds"].first["pods"].first

        assert_equal table["seats"].second["player"], table["winner"]
      end

      test "a Discord name changed or unlinked brings it back, a sign-in with the same one does not" do
        @t.update_columns(player_names: "discord") # rubocop:disable Rails/SkipsModelValidations
        identity = final_order.first.player.user.identities.create!(provider: "discord", uid: "1", name: "kakah")
        age(@t, 3.days.ago)
        identity.reload.update!(name_checked_at: Time.current)
        ask since: 1.hour.ago.to_i

        assert_empty json["tournaments"]
        identity.update!(name: "kakah2")

        assert_back
        assert_equal "kakah2", json["tournaments"].first["standings"].first["name"]
        age(@t, 3.days.ago)
        identity.reload.destroy!

        assert_back
      end

      test "an organizer put back on the site brings theirs" do
        Events::OnSite.switch(@t.event_organizer, on: false)
        age(@t, 3.days.ago)
        ask

        assert_empty json["tournaments"]
        Events::OnSite.switch(@t.event_organizer.reload, on: true)

        assert_back
      end

      test "partners always in the same order" do
        first, second = final_order
        first.update_columns(commander: "Tymna the Weaver / Kraum, Ludevic's Opus") # rubocop:disable Rails/SkipsModelValidations
        second.update_columns(commander: "Kraum, Ludevic's Opus / Tymna the Weaver") # rubocop:disable Rails/SkipsModelValidations
        ask

        assert_equal(["Kraum, Ludevic's Opus / Tymna the Weaver"] * 2,
                     json["tournaments"].first["standings"].first(2).pluck("commander"))
      end

      test "an older event's own switch does not show the list of who keeps it" do
        entry = final_order.first
        entry.update_columns(decklist: "https://moxfield.com/decks/x") # rubocop:disable Rails/SkipsModelValidations
        @t.update_columns(decklist_rule: "organizer", show_decklists: true) # rubocop:disable Rails/SkipsModelValidations
        entry.player.user.update!(share_decklists: false)
        ask

        assert_nil json["tournaments"].first["standings"].first["decklist"]
      end

      test "a since that is no moment, or one still to come, is refused" do
        ["yesterday", "2026-13-40", "-5", 1.week.from_now.to_i, (Time.current.to_f * 1000).to_i].each do |since|
          ask since: since

          assert_response :bad_request, since.to_s
          assert_equal "bad_since", json["error"]
        end
        get "/api/v1/tournaments?since[]=1", headers: bearer

        assert_response :bad_request
        ask since: "0000-01-01"

        assert_response :success
      end

      test "ten a page" do
        now = Time.current
        10.times { |i| copy_of_the_row(now - i.minutes) }
        ask

        assert_equal [1, 2, 10], [json["page"], json["pages"], json["tournaments"].size]
        first = json["tournaments"].pluck("id")
        ask page: 2

        assert_equal [2, 1], [json["page"], json["tournaments"].size]
        assert_empty first & json["tournaments"].pluck("id")
        ["0", "x", "-1"].each do |page|
          ask page: page

          assert_equal first, json["tournaments"].pluck("id")
        end
        ask page: 999_999_999

        assert_empty json["tournaments"]
      end

      test "the questions to the database do not grow with the list" do
        ask
        one = count_queries { ask }
        2.times { finished_tournament }

        assert_operator count_queries { ask }, :<=, one
      end

      test "only with a key, and not with the module off" do
        get "/api/v1/tournaments"

        assert_response :unauthorized
        assert_equal "key_needed", json["error"]
        Features.settings = Features.settings.merge(api: false)
        ask

        assert_response :not_found
      ensure
        Features.settings = nil
      end

      private

      def json = response.parsed_body
      def bearer = { "Authorization" => "Bearer #{@token}" }
      def ask(**params) = get("/api/v1/tournaments", params: params, headers: bearer)
      def final_order = @t.event_participants.includes(player: :user).order(:final_position).to_a

      def assert_back
        ask since: 1.hour.ago.to_i

        assert_equal [@t.id], json["tournaments"].pluck("id")
      end

      def id_of(entry)
        ask
        rows = json["tournaments"].flat_map { |tournament| tournament["standings"] }
        rows.find { |row| row["name"] == entry.reload.name }["player"]
      end

      def count_queries(&block)
        counter = ->(*, payload) { @queries += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:cached] }
        @queries = 0
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
        @queries
      end

      # As if nothing of it had been touched since that moment.
      def age(tournament, time)
        rounds = tournament.rounds
        pods = Pod.where(round: rounds)
        players = Player.where(id: tournament.event_participants.select(:player_id))
        [Event.where(id: tournament.id), tournament.event_participants, rounds, pods, Seating.where(pod: pods),
         Result.where(round: rounds), User.where(id: players.select(:user_id))]
          .each { |rows| rows.update_all(updated_at: time) } # rubocop:disable Rails/SkipsModelValidations
      end

      # Another finished tournament with one player, cheap to make.
      def copy_of_the_row(time)
        t = Tournament.create!(name: "T #{SecureRandom.hex(3)}", event_organizer: @t.event_organizer, start_time: time,
                               end_time: time + 1.hour, address: "Rua 1, Porto", maximum_participants: 16)
        t.event_participants.create!(player: players(:player_one), accepted_terms: true)
          .update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
        t.update_columns(state: Tournament.states["finished"]) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end
end
