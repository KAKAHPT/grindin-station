# frozen_string_literal: true

require "test_helper"

module Play
  class PairingsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @tournament.update_columns(swiss_rounds_count: 3, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true)
    end

    test "a visitor sees the latest published round: tables, status and seats in order" do
      get play_pairings_path(@tournament.slug)

      assert_response :success
      assert_select "[data-event-header] h1", text: "#{@tournament.name} · Pairings"
      assert_select "[data-controller=pod-filter][data-pod-filter-cards-value^='[data-pairing-table]']" do
        # Permanent, so a live morph refresh keeps the typed text (the controller re-filters on turbo:morph).
        assert_select "input#pairings-search[type=search][data-turbo-permanent][data-pod-filter-target=input]" \
                      "[data-action='input->pod-filter#filter']"
      end
      assert_select "[data-your-table]", count: 0
      @round.pods.preload(seatings: { event_participant: { player: :user } }).find_each do |pod|
        assert_select "[data-pod-number='#{pod.number}']" do
          assert_select "h3", text: /Table\s+#{pod.number}/
          names = pod.seatings.map { |seating| seating.event_participant.name }
          assert_select "li[data-seat]" do |rows|
            assert_equal (1..names.size).map(&:to_s), rows.pluck("data-seat")
            assert_equal(names, rows.map { |row| row.at_css("[data-name]").text.strip })
            assert_equal(names, rows.map { |row| row.at_css("[data-name]")["data-name"] })
          end
        end
      end
      # Said once, above the tables (2026-12-24).
      assert_select "[data-round-waiting]", text: "Waiting to start", count: 1
      assert_select "[data-pod-status]", count: 0
      assert_select "a[href*='/organizer/']", count: 0
      assert_select "main button", count: 0
    end

    test "a signed-in player sees their own table first, marked Your table and You" do
      mine = @round.pods.order(:number).last
      me = mine.seatings.first.event_participant
      me.player.user.update!(password: "password123")
      post session_path, params: { session: { email_address: me.player.user.email_address, password: "password123" } }

      get play_pairings_path(@tournament.slug)

      assert_select "[data-pairings] article" do |cards|
        assert_equal mine.number.to_s, cards.first["data-pod-number"]
        assert_equal @round.pods.count, cards.size
      end
      assert_select "[data-pairings] article:first-child[data-my-table]" do
        assert_select "[data-your-table]", text: "Your table"
        assert_select "li[data-me][data-participant-id=?]", me.id, text: /You/
      end
      assert_select "[data-your-table]", count: 1
      assert_select "li[data-me]", count: 1
    end

    test "a running round shows the time left" do
      @round.update!(started_at: 10.minutes.ago)

      get play_pairings_path(@tournament.slug)

      # Only the time since 2026-12-13: in the banner and beside the search (test/controllers/play/round_clock_test.rb).
      assert_select "[data-round-clock=banner]", text: /\A\s*\d\d:\d\d\s*\z/
      assert_select ".evhead-state", text: /· live\z/
    end

    test "the nav links the pairings and the new standings" do
      get play_pairings_path(@tournament.slug)

      assert_select "nav[data-play-nav] a[href=?][aria-current=page]", play_pairings_path(@tournament.slug),
                    text: "Pairings"
      assert_select "nav[data-play-nav] a[href=?]", play_standings_path(@tournament.slug), text: "Standings"
    end

    # Every table said Playing; only what is out of the ordinary has a word.
    test "a running round's tables say nothing, but for a result to confirm, in review or disputed" do
      @round.update!(started_at: Time.current)
      get play_pairings_path(@tournament.slug)

      assert_select "[data-pod-status], [data-round-waiting]", count: 0

      first, second = @round.pods.order(:number).to_a
      first.update!(pending_result: { "winner" => first.seatings.first.event_participant_id })
      second.update!(disputed: true)
      get play_pairings_path(@tournament.slug)

      assert_select "[data-pod-status]", count: 2
      assert_select "[data-pod-number='#{first.number}'] [data-pod-status]", text: "Pending"
      assert_select "[data-pod-number='#{second.number}'] [data-pod-status]", text: "Disputed"

      first.update!(review_requested_at: Time.current)
      get play_pairings_path(@tournament.slug)
      assert_select "[data-pod-number='#{first.number}'] [data-pod-status]", text: "Review"
    end

    test "the TV screen keeps every table's state" do
      @round.update!(started_at: Time.current)
      get play_screen_path(@tournament.slug)

      assert_select ".screen-tables [data-pod-status]", text: "Playing", count: @round.pods.count
    end

    test "a completed table marks the winner and a drawn one shows Draw" do
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 2, 2 => :draw })
      winner = @round.pods.find_by!(number: 1).seatings.find_by!(order: 3).event_participant

      get play_pairings_path(@tournament.slug)

      assert_select "[data-pod-number='1']" do
        assert_select "[data-pod-status]", count: 0 # the trophy says it
        assert_select "li[data-winner]", count: 1
        assert_select "li[data-winner][data-participant-id=?]", winner.id
      end
      assert_select "[data-pod-number='2']" do
        assert_select "[data-draw]", text: "Draw"
        assert_select "[data-pod-status]", count: 0
        assert_select "li[data-winner]", count: 0
      end
      assert_select "article.px-draw", count: 1
      assert_select "article.px-draw[data-pod-number='2']"
    end

    test "a table that ended without a winner or a draw says Finished" do
      TournamentBuilder.play_round!(@tournament, winners: { 1 => :nobody, 2 => 0 })
      get play_pairings_path(@tournament.slug)

      assert_select "[data-pod-number='1'] [data-pod-status]", text: "Finished"
      assert_select "[data-pod-status]", count: 1
    end

    test "?round=N shows an earlier closed round; an unpublished round is not found" do
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => 0 })
      @tournament.rounds.create!(type: SwissRound, number: 2).update!(published: true)
      third = @tournament.rounds.create!(type: SwissRound, number: 3)

      get play_pairings_path(@tournament.slug)
      assert_select "[data-round-number='2']"

      get play_pairings_path(@tournament.slug, round: 1)
      assert_response :success
      assert_select "[data-round-number='1']"
      assert_select "[data-round-selector] a[href=?]", play_pairings_path(@tournament.slug, round: 2)

      get play_pairings_path(@tournament.slug, round: third.number)
      assert_response :not_found

      get play_pairings_path(@tournament.slug, round: 99)
      assert_response :not_found
    end

    test "before any round is published the page says so" do
      @round.update!(published: false)

      get play_pairings_path(@tournament.slug)

      assert_response :success
      assert_select "[data-pod-number]", count: 0
      assert_includes response.body, "Waiting for pairings"
    end

    test "commanders only when the event shows them" do
      @round.pods.first.seatings.first.event_participant.update_columns(decklist: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations

      get play_pairings_path(@tournament.slug)
      assert_not_includes response.body, "Kinnan, Bonder Prodigy"

      @tournament.update!(show_commanders_in_standings: true)
      get play_pairings_path(@tournament.slug)
      assert_includes response.body, "Kinnan, Bonder Prodigy"
    end

    test "a decklist that is a web address never shows, even with commanders on" do
      @tournament.update!(show_commanders_in_standings: true)
      @round.pods.first.seatings.first.event_participant.update_columns(decklist: "http://moxfield.com/decks/secret") # rubocop:disable Rails/SkipsModelValidations

      get play_pairings_path(@tournament.slug)

      assert_response :success
      assert_not_includes response.body, "moxfield.com"
    end

    test "every player of a round with a 3-player pod appears exactly once" do
      tournament = TournamentBuilder.build(players: 7, organizer: event_organizers(:standard_organizer))
      round = tournament.rounds.create!(type: SwissRound, number: 1)
      round.update!(published: true)
      assert_equal [3, 4], round.pods.map { |pod| pod.seatings.size }.sort

      get play_pairings_path(tournament.slug)

      assert_each_once(round.seatings.pluck(:event_participant_id))
    end

    test "5 players: the pod of 4 and the bye each appear exactly once" do
      tournament = TournamentBuilder.build(players: 5, organizer: event_organizers(:standard_organizer))
      round = tournament.rounds.create!(type: SwissRound, number: 1)
      round.update!(published: true)
      bye = round.byes.sole.event_participant

      get play_pairings_path(tournament.slug)

      assert_equal 4, round.seatings.count
      assert_each_once(round.seatings.pluck(:event_participant_id) + [bye.id])
    end

    test "byes are listed at the end and every player of the round appears exactly once" do
      tournament = TournamentBuilder.build(players: 32, organizer: event_organizers(:standard_organizer))
      tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 13) # rubocop:disable Rails/SkipsModelValidations
      tournament.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(tournament, winners: (1..8).index_with(0))
      cut = tournament.rounds.create!(type: SingleEliminationRound, number: 2)
      cut.update!(published: true)
      bye = cut.byes.sole.event_participant

      get play_pairings_path(tournament.slug)

      assert_response :success
      assert_select "[data-byes] li[data-participant-id=?] [data-who]", bye.id, text: /#{bye.name}/
      assert_select "[data-byes] [data-me]", count: 0
      assert_each_once(cut.seatings.pluck(:event_participant_id) + [bye.id])

      bye.player.user.update!(password: "password123")
      post session_path, params: { session: { email_address: bye.player.user.email_address, password: "password123" } }
      get play_pairings_path(tournament.slug)
      assert_select "[data-byes] li[data-participant-id=?][data-me] [data-you]", bye.id, text: "You"
      assert_select "[data-me]", count: 1
    end

    test "the page follows the event's pairings stream and morph-refreshes, on any round" do
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => 0 })
      @tournament.rounds.create!(type: SwissRound, number: 2).update!(published: true)
      signed = Turbo::StreamsChannel.signed_stream_name(LiveBroadcasts.pairings_stream(@tournament.id, :en))

      [play_pairings_path(@tournament.slug), play_pairings_path(@tournament.slug, round: 1)].each do |path|
        get path

        assert_select "turbo-cable-stream-source[signed-stream-name=?]", signed
        assert_select "meta[name='turbo-refresh-method'][content='morph']"
      end
    end

    test "renders in portuguese" do
      get play_pairings_path(@tournament.slug, locale: "pt")

      assert_response :success
      assert_select "[data-event-header] h1", text: "#{@tournament.name} · Pairings"
      assert_select "h3", text: /Mesa\s+1/
    end

    private

    def assert_each_once(expected_ids)
      shown = css_select("[data-participant-id]").pluck("data-participant-id")
      assert_equal expected_ids.sort, shown.sort
      assert_equal shown.uniq, shown
    end
  end
end
