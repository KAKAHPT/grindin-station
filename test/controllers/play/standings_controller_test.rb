# frozen_string_literal: true

require "test_helper"

module Play
  class StandingsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @tournament.update_columns(seed: 99, swiss_rounds_count: 2, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
      @tournament.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => :draw })
    end

    test "a visitor sees the standings in the play layout" do
      get play_standings_path(@tournament.slug)

      assert_response :success
      assert_select "[data-event-header] h1", text: "#{@tournament.name} · Standings"
      assert_select "tbody tr:not([data-standing-detail])", 8
      assert_select "th", text: "Seats", count: 0
      assert_select "tbody span[role=img]", count: 0
      assert_select "tr[data-me]", count: 0
      assert_select "nav[data-play-nav] a[href=?][aria-current=page]", play_standings_path(@tournament.slug)
      assert_select "turbo-frame#modal", count: 0
    end

    test "the search box narrows the standings to matching names, each keeping its place" do
      rows = Feeds::Standings.ranked(@tournament, EventParticipant.standings_for(@tournament))
      target = rows[5]

      get play_standings_path(@tournament.slug, q: target.name.swapcase)

      assert_select "[data-standings-search] input[name=q][value=?]", target.name.swapcase
      assert_select "tbody tr:not([data-standing-detail])", 1
      assert_select "tbody tr##{ActionView::RecordIdentifier.dom_id(target)} th:first-child", text: "6"

      get play_standings_path(@tournament.slug, q: "zzz-nobody")
      assert_select "tbody tr:not([data-standing-detail])", 0
      assert_select "[data-standings-no-match]"
    end

    # The row is lighter; no "You" chip since 2026-12-14 (owner: it only took the name's room).
    test "a signed-in player's row is highlighted, without a You chip; there are no seats" do
      me = @tournament.event_participants.order(:created_at).first
      me.player.user.update!(password: "password123")
      post session_path, params: { session: { email_address: me.player.user.email_address, password: "password123" } }

      get play_standings_path(@tournament.slug)

      assert_select "tr[data-me]", count: 1
      assert_select "tr#event_participant_#{me.id}[data-me]"
      assert_select "[data-you]", count: 0
      assert_select "th", text: "Seats", count: 0
    end

    test "the organizer modal has no Seats column either" do
      get tournament_event_participants_path(@tournament), headers: { "Turbo-Frame" => "modal" }

      assert_select "tbody tr:not([data-standing-detail])", 8
      assert_select "th", text: "Seats", count: 0
      assert_select "tbody span[role=img]", count: 0
      assert_select "tr[data-me]", count: 0
    end

    test "the page follows the event's standings stream and refreshes by morph; the modal does not" do
      signed = Turbo::StreamsChannel.signed_stream_name(LiveBroadcasts.standings_stream(@tournament.id, :en))

      get play_standings_path(@tournament.slug)

      assert_select "turbo-cable-stream-source[signed-stream-name=?]", signed
      assert_select "meta[name='turbo-refresh-method'][content='morph']"

      get tournament_event_participants_path(@tournament), headers: { "Turbo-Frame" => "modal" }

      assert_select "turbo-cable-stream-source", count: 0
    end

    test "the old standings address redirects to the new one" do
      get tournament_event_participants_path(@tournament, locale: "pt")

      assert_response :found
      assert_redirected_to play_standings_path(@tournament.slug, locale: "pt")
    end

    test "the old standings address inside the modal frame stays a modal" do
      get tournament_event_participants_path(@tournament), headers: { "Turbo-Frame" => "modal" }

      assert_response :success
      assert_select "turbo-frame#modal"
    end

    test "a finished event shows final standings with the top cut positions first" do
      ranked = @tournament.event_participants.order(:created_at).to_a
      ranked.last.update!(final_position: 1)
      ranked.first.update!(final_position: 2)
      @tournament.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations

      get play_standings_path(@tournament.slug)

      assert_select "[data-event-header] h1", text: "#{@tournament.name} · Final standings"
      assert_select "tbody tr:not([data-standing-detail])" do |rows|
        assert_equal [ranked.last, ranked.first].map { |p| "event_participant_#{p.id}" }, rows.first(2).pluck("id")
      end
      assert_select "tbody tr:first-child [data-final-position]", text: "1"

      get play_standings_path(@tournament.slug, locale: "pt")
      assert_select "[data-event-header] h1", text: "#{@tournament.name} · Classificação final"
    end

    test "movement arrows: none in the public standings, up, down and unchanged in the organizer roster" do
      up, down, same, fresh = @tournament.event_participants.order(:created_at).first(4)
      { up => [3, 2], down => [1, 3], same => [2, 2], fresh => [nil, 4] }.each do |participant, ranks|
        ranks.each.with_index(1) do |rank, number|
          next unless rank

          @tournament.standings_snapshots.create!(round_number: number, event_participant: participant, rank: rank)
        end
      end

      # The public table is Rank, Player, Pts, Win %, ... (owner, 2026-12-05): no movement column.
      get play_standings_path(@tournament.slug)
      assert_select "[data-movement]", count: 0
      get tournament_event_participants_path(@tournament), headers: { "Turbo-Frame" => "modal" }
      assert_select "[data-movement]", count: 0

      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
      get organizer_tournament_event_participants_path(@tournament)
      assert_select "tr#event_participant_#{up.id} [data-movement]", text: /▲1/
      assert_select "tr#event_participant_#{up.id} [data-movement][title=?]", "Up 1 place since the last round"
      assert_select "tr#event_participant_#{down.id} [data-movement]", text: /▼2/
      assert_select "tr#event_participant_#{same.id} [data-movement]", text: /–/
      assert_select "tr#event_participant_#{fresh.id} [data-movement]", count: 0
    end

    test "the Beaten and Unique columns and their help show only when the organizer turns them on" do
      get play_standings_path(@tournament.slug)

      assert_response :success
      assert_select "thead th", text: /\A\s*(Beaten|Unique)\s*\z/, count: 0
      assert_select "#tooltip-beaten, #tooltip-unique", count: 0
      assert_select "[role=tooltip]", text: I18n.t("standings.help.beaten"), count: 0
      assert_select "[role=tooltip]", text: I18n.t("standings.help.unique"), count: 0
      assert_select "thead th", text: /\A\s*OWP\s*\z/
      # No W-L-D column in a multiplayer table (owner, 2026-12-05): Pts, Win %, OWP and the phone's "+" (no movement
      # cell while no row has moved).
      assert_select "thead th", text: /\A\s*#{I18n.t('standings.columns.wld')}\s*\z/, count: 0
      assert_select "#tooltip-wld", count: 0
      assert_select "tbody tr:first-child td", 4

      @tournament.update_columns(show_beaten_in_standings: true, show_unique_in_standings: true) # rubocop:disable Rails/SkipsModelValidations
      get play_standings_path(@tournament.slug)

      assert_select "thead th", text: /\A\s*Beaten\s*\z/, count: 1
      assert_select "thead th", text: /\A\s*Unique\s*\z/, count: 1
      assert_select "[role=tooltip]", text: I18n.t("standings.help.beaten")
      assert_select "[role=tooltip]", text: I18n.t("standings.help.unique")
      assert_select "tbody tr:first-child td", 6

      @tournament.update_columns(show_unique_in_standings: false) # rubocop:disable Rails/SkipsModelValidations
      get tournament_event_participants_path(@tournament), headers: { "Turbo-Frame" => "modal" }

      assert_select "thead th", text: /\A\s*Beaten\s*\z/, count: 1
      assert_select "thead th", text: /\A\s*Unique\s*\z/, count: 0
      assert_select "tbody tr:first-child td", 4
    end

    test "hidden until the end: a running tournament shows the notice and no table, a finished one the table" do
      @tournament.update_columns(hide_standings_until_finished: true) # rubocop:disable Rails/SkipsModelValidations

      get play_standings_path(@tournament.slug)

      assert_response :success
      assert_select "[data-standings-hidden].card", text: /Standings are published when the tournament ends/
      assert_select "table", count: 0
      assert_select "nav[data-play-nav] a[href=?]", play_standings_path(@tournament.slug)

      get play_standings_path(@tournament.slug, locale: "pt")
      assert_select "[data-standings-hidden]", text: /As classificações são publicadas quando o torneio terminar/

      get tournament_event_participants_path(@tournament), headers: { "Turbo-Frame" => "modal" }
      assert_select "[data-standings-hidden]"
      assert_select "table", count: 0

      @tournament.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations
      get play_standings_path(@tournament.slug)

      assert_select "[data-standings-hidden]", count: 0
      assert_select "tbody tr:not([data-standing-detail])", 8
    end

    test "the organizer roster shows Beaten and Unique and the full table whatever the display options" do
      @tournament.update_columns(hide_standings_until_finished: true) # rubocop:disable Rails/SkipsModelValidations
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }

      get organizer_tournament_event_participants_path(@tournament)

      assert_response :success
      assert_select "th", text: /\A\s*Beaten\s*\z/
      assert_select "th", text: /\A\s*Unique\s*\z/
      assert_select "[data-standings-hidden]", count: 0
      assert_select "table"
    end

    test "no arrows before two rounds have closed" do
      ::Standings::Snapshot.call(@tournament, @tournament.rounds.first)

      get play_standings_path(@tournament.slug)

      assert_select "[data-movement]", count: 0
    end
  end
end
