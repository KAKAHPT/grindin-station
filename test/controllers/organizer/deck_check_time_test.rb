# frozen_string_literal: true

require "test_helper"

module Organizer
  # The deck check's row that gives the table its time back: when it shows, what it says, what each save answers and
  # where the minutes are seen afterwards.
  class DeckCheckTimeTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @pod = @round.pods.order(:number).first
      @participant = @pod.event_participants.first
      @judge = User.create!(name: "Ana", email_address: "ana@example.com", password: "password123")
      EventStaff.create!(event: @event, user: @judge, role: "judge")
      post session_path, params: { session: { email_address: @judge.email_address, password: "password123" } }
      get organizer_tournament_judge_calls_path(@event) # shows the notice of the sign-in
    end

    test "the row says where its minutes come from, in three languages, with the switch on" do
      { "en" => ["Give the table time", "1 minute of deck check, plus 4 in Commander."],
        "pt" => ["Dar tempo à mesa", "1 minuto do deck check, mais 4 em Commander."],
        "es" => ["Dar tiempo a la mesa", "1 minuto del deck check, más 4 en Commander."] }.each do |locale, words|
        open_check(locale: locale)

        assert_select "[data-table-time]" do
          assert_select "label", text: words.first
          assert_select "[data-table-time-line]", text: words.last
          assert_select "input.switch[role=switch][checked][name='deck_check[give_time]']", count: 1
          assert_select "input[type=number][name='deck_check[minutes]'][value='5'][min='1'][max='60']:not([disabled])"
        end
      end
    end

    test "a 1v1 match gets three more" do
      duel = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), format: "one_v_one")
      EventStaff.create!(event: duel, user: @judge, role: "judge")
      pod = duel.rounds.create!(type: SwissRound, number: 1).tap { |round| round.update!(published: true) }.pods.first
      open_check(event: duel, pod: pod, locale: "pt")

      assert_select "[data-table-time-line]", text: "1 minuto do deck check, mais 3 em 1v1."
    end

    test "no row without a table or once it has its result" do
      get new_organizer_tournament_deck_check_path(@event, participant_id: @participant.id)
      assert_select "form[data-deck-check-form]"
      assert_select "[data-table-time]", count: 0

      Results::Apply.call(pod: @pod, type: "Win", winner: @participant)
      open_check
      assert_select "[data-table-time]", count: 0
    end

    test "the time goes to the table, and the sheet and the document say it" do
      save(minutes: 13)

      assert_equal 13, @pod.reload.extra_time
      assert_equal "Table 1: 13 min of extra time.", flash[:notice]
      get response.location, headers: { "Turbo-Frame" => "modal" }
      assert_select "[data-table-time-said]", text: "Table 1: 13 min of extra time."
      assert_select "[data-deck-check=ok]", text: /All good · took \d+ min · 13 min given to the table/

      open_document
      assert_select "[data-doc-section=checks] th", text: "Extra time"
      assert_select "[data-doc-check] td", text: "+13 min"
    end

    test "opened as a page, the corner says it, once" do
      save(minutes: 13)
      follow_redirect!

      assert_select "#notices [data-flash]", count: 1, text: "Table 1: 13 min of extra time."
      assert_select "[data-table-time-said]", count: 0
    end

    test "a check with the switch off gives nothing and says nothing of it" do
      save(give_time: nil)

      assert_equal [0, nil, nil], [@pod.reload.extra_time, flash[:notice], flash[:alert]]
      get organizer_tournament_judge_sheet_path(@event, @participant, tab: "checks")
      assert_select "[data-deck-check=ok]", text: /given to the table/, count: 0
      open_document
      assert_select "[data-doc-section=checks] th", text: "Extra time", count: 0
    end

    test "a problem found gives the time too, and the penalty form says it" do
      save(minutes: 7, outcome: "problem", body: "99 cards")

      assert_equal 7, @pod.reload.extra_time
      get response.location, headers: { "Turbo-Frame" => "modal" }
      assert_select "[data-table-time-said]", text: "Table 1: 7 min of extra time."
      assert_select "select[name='infraction[category]'] option[selected][value=deck_problem]"
    end

    test "a notice of something else is not said there, and still shows on the next page" do
      infraction = Infraction.create!(event: @event, player: @participant.player, kind: "tournament_errors",
                                      category: "deck_problem", penalty: "warning", description: "99 cards")
      delete organizer_tournament_event_participant_infraction_path(@event, @participant, infraction)
      frame = { headers: { "Turbo-Frame" => "modal" } }

      get(organizer_tournament_judge_sheet_path(@event, @participant, tab: "checks"), **frame)
      assert_select "[data-table-time-said]", count: 0
      get(new_organizer_tournament_infraction_path(@event, player_id: @participant.player_id), **frame)
      assert_select "[data-table-time-said]", count: 0
      get organizer_tournament_judge_calls_path(@event)
      assert_select "[data-flash=notice]", text: "Infraction removed."
    end

    test "the next check of the same table starts with the switch off and says what it got" do
      save(minutes: 13)
      { "en" => "This table already got 13 minutes for a deck check.",
        "pt" => "Esta mesa já recebeu 13 minutos por um deck check.",
        "es" => "Esta mesa ya recibió 13 minutos por un deck check." }.each do |locale, line|
        open_check(participant: @pod.event_participants.second, locale: locale)

        assert_select "[data-table-time-line]", text: line
        assert_select "input[name='deck_check[give_time]']:not([checked])", count: 1
        assert_select "input[name='deck_check[minutes]'][disabled]", count: 1
        assert_select "input[type=hidden][name='deck_check[known_time]'][value='13']", count: 1
      end
    end

    test "four lists of one table checked from forms opened together give the time once" do
      @pod.event_participants.each { |participant| save(minutes: 13, participant: participant) }

      assert_equal [4, 13], [DeckCheck.count, @pod.reload.extra_time]
      assert_equal "The check is saved. The table had already got 13 minutes for another deck check, " \
                   "so it got no more.", flash[:alert]
    end

    test "a table that finished or went meanwhile: the check is saved and a sentence says no time was given" do
      open_check
      Results::Apply.call(pod: @pod, type: "Win", winner: @participant)
      save(minutes: 13)
      over = "The check is saved. The table is not playing any more, so it got no extra time."
      assert_equal [1, 0, over], [DeckCheck.count, @pod.reload.extra_time, flash[:alert]]

      @round.destroy!
      save(minutes: 13)
      assert_redirected_to organizer_tournament_judge_sheet_path(@event, @participant, tab: "checks")
      assert_equal [2, over], [DeckCheck.count, flash[:alert]]
    end

    test "refused minutes draw the form again as it was typed" do
      save(minutes: "90", body: "All there")

      assert_response :unprocessable_content
      assert_equal [0, 0], [DeckCheck.count, @pod.reload.extra_time]
      assert_select "[role=alert]", text: I18n.t("organizer.judge_calls.custom_time_refused")
      assert_select "input[name='deck_check[minutes]'][value='90'][data-typed]"
      assert_select "input[name='deck_check[give_time]'][checked]"
      assert_select "textarea[name='deck_check[body]']", text: "All there"
    end

    test "a problem without its words keeps the switch and the minutes" do
      save(outcome: "problem", body: " ", minutes: "9")
      assert_response :unprocessable_content
      assert_select "[role=alert]", text: "Say what was wrong before saving a problem."
      assert_select "input[name='deck_check[minutes]'][value='9']"

      save(outcome: "problem", body: " ", give_time: nil)
      assert_select "input[name='deck_check[give_time]']:not([checked])", count: 1
      assert_select "input[name='deck_check[minutes]'][disabled]", count: 1
    end

    test "a league's game gets it too" do
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      EventStaff.create!(event: league, user: @judge, role: "judge")
      pod = LeagueBuilder.fill_table!(league, league.event_participants.to_a)
      player = league.event_participants.first
      get new_organizer_league_deck_check_path(league, participant_id: player.id, pod_id: pod.id)
      assert_select "[data-table-time-line]", text: "1 minute of deck check, plus 4 in Commander."

      post organizer_league_deck_checks_path(league), params: form(player, pod, minutes: 6)
      assert_equal 6, pod.reload.extra_time
      assert_equal "Game #{pod.round.number}: 6 min of extra time.", flash[:notice]
    end

    private

    def open_check(event: @event, pod: @pod, participant: pod.event_participants.first, **)
      get new_organizer_tournament_deck_check_path(event, participant_id: participant.id, pod_id: pod.id, **)
      assert_response :success
    end

    def open_document
      @event.update_column(:state, "finished") # rubocop:disable Rails/SkipsModelValidations
      get organizer_tournament_infraction_document_path(@event)
    end

    def save(participant: @participant, **)
      post organizer_tournament_deck_checks_path(@event), params: form(participant, @pod, **)
    end

    def form(participant, pod, **typed)
      { deck_check: { event_participant_id: participant.id, pod_id: pod.id, outcome: "ok", give_time: "1",
                      known_time: "0", started_at: 3.minutes.ago.iso8601, **typed }.compact }
    end
  end
end
