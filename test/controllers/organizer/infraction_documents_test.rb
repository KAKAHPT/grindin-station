# frozen_string_literal: true

require "test_helper"

module Organizer
  # The infraction document: what the Judge Center recorded in an event, to print or keep, once the event is over.
  class InfractionDocumentsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    START = Time.zone.local(2026, 12, 12, 10, 0)

    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @event.update_columns(start_time: START, end_time: START + 10.hours) # rubocop:disable Rails/SkipsModelValidations
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update_columns(published: true, started_at: START, finished_at: START + 102.minutes) # rubocop:disable Rails/SkipsModelValidations
      @pod = @round.pods.order(:number).first
      @player = @pod.event_participants.first
      @judge = staff("Jo Judge", "judge")
      finish
    end

    test "the button stands in the Judge Center's window once the tournament is over, not before" do
      sign_in_as(@judge)
      get organizer_tournament_infraction_log_path(@event, round: 1)
      assert_select "a[data-infraction-document][target=_blank][href='#{document}']", text: "Export infraction document"

      finish("swiss")
      get organizer_tournament_infraction_log_path(@event, round: 1)
      assert_select "a[data-infraction-document]", count: 0
      get document
      assert_redirected_to organizer_tournament_judge_calls_path(@event)
    end

    test "only the event's organizers and judges open it" do
      [@judge, users(:organizer_user)].each do |user|
        sign_in_as(user)
        get document
        assert_response :success, user.name
      end
      [staff("Sam Scorer", "scorekeeper"), staff("Cas Caster", "caster"), users(:player_one)].each do |user|
        sign_in_as(user)
        get document
        assert_response :redirect, user.name
      end
    end

    test "each opening is written in the audit" do
      sign_in_as(@judge)
      assert_difference -> { AuditEvent.where(action: "data_exported").count }, 1 do
        get document
      end
      assert_equal "infractions", AuditEvent.where(action: "data_exported").last.data["kind"]
    end

    test "an infraction: when, where, who, what, the penalty, the judge and what happened" do
      Infraction.create!(event: @event, player: @player.player, pod: @pod, kind: "tournament_errors",
                         category: "slow_play", penalty: "game_loss", description: "Two warnings before",
                         given_by: @judge, created_at: START + 42.minutes)
      sign_in_as(@judge)
      get document

      row = css_select("[data-doc-infraction]").sole.css("td").map { |cell| cell.text.squish }
      assert_equal ["10:42", "1", @pod.number.to_s, @player.real_name, "Tournament errors: Slow play", "Game loss",
                    "Jo Judge", "Two warnings before"], row
    end

    test "a judge call: who called, why, the judge, how long they waited and it took, the time given" do
      call(created: 39, acknowledged: 41, closed: 45, reason: "Missed trigger", time_given: 4)
      sign_in_as(@judge)
      get document

      row = css_select("[data-doc-call]").sole.css("td").map { |cell| cell.text.squish }
      assert_equal ["10:39", "1", @pod.number.to_s, @player.real_name, "Missed trigger", "Jo Judge", "2 min", "4 min",
                    "+4 min"], row
      assert_select "[data-doc-figure=wait]", text: /2 min/
    end

    test "a call nobody answered says so, and does not count in the average" do
      call(created: 10, acknowledged: 12, closed: 13, reason: "One")
      JudgeCall.create!(event: @event, pod: @event.pods.order(:number).last, participant: @player, reason: "Two")
        .update_columns(status: "unanswered", created_at: START + 20.minutes, closed_at: START + 25.minutes) # rubocop:disable Rails/SkipsModelValidations
      sign_in_as(@judge)
      get document

      assert_select "[data-doc-call]", count: 2
      assert_match(/Nobody went/, css_select("[data-doc-call]").last.text)
      assert_select "[data-doc-figure=wait]", text: /2 min/
    end

    test "a call resolved without a judge taking it first waited all that time and took none" do
      call(created: 10, acknowledged: 16, closed: 16, reason: "Quick one")
      sign_in_as(@judge)
      get document

      row = css_select("[data-doc-call]").sole.css("td").map { |cell| cell.text.squish }
      assert_equal ["6 min", ""], row[6..7]
    end

    test "a call the staff opened names who opened it and leaves the average alone" do
      JudgeCall.create!(event: @event, pod: @pod, details: [{ kind: "opened_by", name: "Jo Judge" }])
        .update_columns(status: "closed", acknowledged_by_user_id: @judge.id, created_at: START, # rubocop:disable Rails/SkipsModelValidations
                        acknowledged_at: START, closed_at: START + 3.minutes)
      sign_in_as(@judge)
      get document

      row = css_select("[data-doc-call]").sole.css("td").map { |cell| cell.text.squish }
      assert_equal ["Jo Judge", "", "Jo Judge", "", "3 min"], row[3..7]
      assert_select "[data-doc-figure=wait]", count: 0
    end

    test "a call closed long after its round, by an update from a computer, lasts until the round ended" do
      call(created: 90, acknowledged: 95, closed: 400, reason: "Late")
      sign_in_as(@judge)
      get document

      row = css_select("[data-doc-call]").sole.css("td").map { |cell| cell.text.squish }
      assert_equal ["5 min", "7 min"], row[6..7]
    end

    test "the stopwatch has a column of its own once it was used" do
      call(created: 10, acknowledged: 11, closed: 20, reason: "Measured")
      sign_in_as(@judge)
      get document
      assert_no_match(/Stopwatch/, response.body)

      JudgeCall.last.update_columns(timer_started_at: START + 12.minutes, timer_stopped_at: START + 18.minutes) # rubocop:disable Rails/SkipsModelValidations
      get document
      row = css_select("[data-doc-call]").sole.css("td").map { |cell| cell.text.squish }
      assert_equal ["9 min", "6 min", ""], row[7..9]
    end

    test "the rounds: start, end, length and the tables with extra time" do
      @pod.update_columns(extra_time: 7) # rubocop:disable Rails/SkipsModelValidations
      sign_in_as(@judge)
      get document

      row = css_select("[data-doc-round]").sole.css("td").map { |cell| cell.text.squish }
      assert_equal ["1", "10:00", "11:42", "1 h 42 min", "Table #{@pod.number} (+7 min)"], row
      assert_select "[data-doc-figure=extra]", text: /1/
    end

    test "deck checks and notes come with who wrote them" do
      DeckCheck.create!(event: @event, event_participant: @player, user: @judge, pod: @pod, round_number: 1,
                        table_number: @pod.number, outcome: "problem", body: "99 cards",
                        started_at: START - 9.minutes, created_at: START)
      JudgeNote.create!(event: @event, pod: @pod, user: @judge, round_number: 1, table_number: @pod.number,
                        body: "Slow table", created_at: START)
      sign_in_as(@judge)
      get document

      check = css_select("[data-doc-check]").sole.text
      assert_match(/#{@player.real_name}.*Problem found.*Jo Judge.*9 min.*99 cards/m, check)
      assert_match(/Slow table/, css_select("[data-doc-note]").sole.text)
    end

    test "with nothing recorded it says so and leaves the empty lists out" do
      sign_in_as(@judge)
      get document

      assert_select "[data-doc-none=infractions]"
      assert_select "[data-doc-none=calls]"
      assert_select "[data-doc-section=checks]", count: 0
      assert_select "[data-doc-section=notes]", count: 0
    end

    test "an event over more than one day writes the day beside the hour" do
      call(created: 39, acknowledged: 41, closed: 45, reason: "Saturday")
      @round.update_columns(finished_at: START + 1.day) # rubocop:disable Rails/SkipsModelValidations
      sign_in_as(@judge)
      get document

      assert_match(/12 Dec, 10:39/, css_select("[data-doc-call]").sole.text)
    end

    test "a league's document names each game and lists the times of those given extra time" do
      league = League.create!(name: "Liga", event_organizer: event_organizers(:standard_organizer),
                              start_time: START, end_time: START + 30.days)
      games =
        [1, 2].map do |number|
          round = LeagueGameRound.create!(event: league, number: number, published: true, started_at: START)
          round.pods.create!(number: 1, clock_started_at: START + number.hours)
        end
      games.last.update_columns(extra_time: 5) # rubocop:disable Rails/SkipsModelValidations
      League.find(league.id).update_columns(state: "finished") # rubocop:disable Rails/SkipsModelValidations
      Infraction.create!(event: league, player: @player.player, pod: games.first, category: "missed_trigger",
                         description: "Forgot it")
      sign_in_as(users(:organizer_user))
      get organizer_league_path(league, tab: "judge")
      assert_select "a[data-infraction-document][href='#{organizer_league_infraction_document_path(league)}']"
      get organizer_league_infraction_document_path(league)

      assert_equal ["Game 1", ""], css_select("[data-doc-infraction] td")[1..2].map(&:text)
      row = css_select("[data-doc-round]").sole.css("td").map { |cell| cell.text.squish }
      assert_equal ["Game 2", "(+5 min)"], [row.first, row.last]
      assert_match(/12:00/, row[1])
    end

    test "in a league, what was written about a game that was cancelled goes by that game" do
      league = League.create!(name: "Liga", event_organizer: event_organizers(:standard_organizer),
                              start_time: START, end_time: START + 30.days)
      League.find(league.id).update_columns(state: "finished") # rubocop:disable Rails/SkipsModelValidations
      game = LeagueGameRound.create!(event: league, number: 12, published: true)
      JudgeNote.create!(event: league, user: @judge, pod: game.pods.create!(number: 1), round_number: 12,
                        table_number: 1, body: "Left early")
      game.pods.delete_all
      sign_in_as(users(:organizer_user))
      get organizer_league_infraction_document_path(league)

      assert_equal ["Game 12", "", "Game 12"], css_select("[data-doc-note] td")[1..3].map(&:text)
    end

    test "notes about tables of different rounds" do
      second = @event.rounds.create!(type: SwissRound, number: 2)
      [@pod, second.pods.first].each do |pod|
        JudgeNote.create!(event: @event, pod: pod, user: @judge, round_number: pod.round.number,
                          table_number: pod.number, body: "Slow table")
      end
      sign_in_as(@judge)
      get document

      assert_select "[data-doc-note]", count: 2
    end

    test "with the date still to be announced, each line carries its day" do
      Tournament.find(@event.id).update_columns(date_tba: true) # rubocop:disable Rails/SkipsModelValidations
      call(created: 39, acknowledged: 41, closed: 45, reason: "Saturday")
      sign_in_as(@judge)
      get document

      assert_match(/12 Dec, 10:39/, css_select("[data-doc-call]").sole.text)
    end

    test "the page is named after the event and the document, which names the PDF" do
      sign_in_as(@judge)
      get document

      assert_select "title", text: "#{@event.name} · Infraction document"
    end

    test "another event's records never come in" do
      other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      Infraction.create!(event: other, player: @player.player, category: "missed_trigger", description: "Elsewhere")
      sign_in_as(@judge)
      get document

      assert_no_match(/Elsewhere/, response.body)
    end

    test "what was typed is written as text, never as markup" do
      Infraction.create!(event: @event, player: @player.player, category: "missed_trigger",
                         description: "<script>alert(1)</script>")
      sign_in_as(@judge)
      get document

      assert_no_match(/<script>alert/, response.body)
    end

    test "it opens in the three languages with no missing text" do
      sign_in_as(@judge)
      call(created: 1, acknowledged: 2, closed: 3, reason: "Why")
      %w[en pt es].each do |locale|
        get document, params: { locale: locale }
        assert_response :success
        assert_no_match(/translation missing|Translation missing/i, response.body)
      end
    end

    private

    def sign_in_as(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def document = organizer_tournament_infraction_document_path(@event)

    def finish(state = "finished")
      Tournament.find(@event.id).update_columns(state: state) # rubocop:disable Rails/SkipsModelValidations
    end

    def staff(name, role)
      User.create!(name: name, email_address: "#{role}-#{SecureRandom.hex(3)}@example.com", password: "password123")
        .tap { |user| EventStaff.create!(event: @event, user: user, role: role) }
    end

    # Minutes after the start.
    def call(created:, acknowledged:, closed:, reason:, time_given: nil)
      JudgeCall.create!(event: @event, pod: @pod, participant: @player, reason: reason)
        .update_columns(status: "closed", acknowledged_by_user_id: @judge.id, time_given: time_given, # rubocop:disable Rails/SkipsModelValidations
                        created_at: START + created.minutes, acknowledged_at: START + acknowledged.minutes,
                        closed_at: START + closed.minutes)
    end
  end
end
