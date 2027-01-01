# frozen_string_literal: true

require "test_helper"

module Organizer
  # The Judge Center's tables still without a result: how many, when their time ends, and "Nobody at the table".
  class TablesWithoutResultTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @event = TournamentBuilder.build(players: 16, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: (@round.duration + 370.seconds).ago)
      @pods = @round.pods.order(:number).to_a
      Results::Apply.call(pod: @pods[0], type: "Draw")
      @pods[1].update!(extra_time: 18)
      @ana = users(:organizer_user).tap { |user| user.update!(password: "password123", name: "Ana Couto") }
      post session_path, params: { session: { email_address: @ana.email_address, password: "password123" } }
    end

    test "three lists with their counts, in three languages" do
      { "en" => ["All 4", "No result 3", "Extra time 1"], "pt" => ["Todas 4", "Sem resultado 3", "Tempo extra 1"],
        "es" => ["Todas 4", "Sin resultado 3", "Tiempo extra 1"] }.each do |locale, words|
        center(locale: locale)

        assert_equal(words, css_select("[data-judge-views] button").map { |button| button.text.strip })
      end
      assert_equal ["", "open extra", "open", "open"], css_select("[data-judge-table]").pluck("data-table-views")
      assert_select "[data-judge-views] button[aria-pressed=true]", count: 1, text: "Todas 4"
    end

    test "a table in a call above is not counted among the tables below" do
      JudgeCalls::Open.call(event: @event, pod: @pods[1], reason: "Rules")
      center(locale: "en")

      assert_equal(["All 3", "No result 2", "Extra time 0"],
                   css_select("[data-judge-views] button").map { |button| button.text.strip })
    end

    test "when the table's time ends or ended, with its extra time, and nothing without a clock" do
      center(locale: "pt")
      assert_equal [nil, "Faltam 12 min", "Acabou há 6 min", "Acabou há 6 min"], ends

      # The final, the event's only round here, has no time limit.
      @event.update_columns(swiss_rounds_count: 0, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      @round.update_columns(type: "SingleEliminationRound") # rubocop:disable Rails/SkipsModelValidations
      center
      assert_equal [nil, nil, nil, nil], ends
      assert_select "[data-judge-nobody]", count: 3
    end

    test "no button before the round starts, and an old page is answered with a sentence" do
      @round.update!(started_at: nil)
      center
      assert_select "[data-judge-watch-menu]", count: 3
      assert_select "[data-judge-nobody], .jt-missing", count: 0

      nobody(@pods[2])
      assert_equal "That round has not started yet.", flash[:alert]
    end

    test "a canceled event offers neither button" do
      JudgeMarks::Watch.call(event: @event, pod: @pods[2], judge: @ana)
      @event.update_columns(state: "canceled") # rubocop:disable Rails/SkipsModelValidations
      center
      assert_select "[data-judge-table]", count: 4
      assert_select "[data-judge-watch-menu], [data-judge-nobody], [data-judge-watching]", count: 0

      nobody(@pods[2])
      assert_equal "That table is not being played any more.", flash[:alert]
    end

    test "Nobody at the table: the line stands in the place of the button, with when the players were told" do
      nobody(@pods[2])
      assert_redirected_to center_path
      Notification.where(kind: "table_result_missing").update_all(created_at: 130.seconds.ago) # rubocop:disable Rails/SkipsModelValidations

      center(locale: "pt")
      assert_select "[data-judge-table='3']" do
        assert_select "[data-judge-nobody]", count: 0
        assert_select "[data-judge-nobody-here] p:first-child", text: "Ninguém na mesa."
        assert_select "[data-judge-nobody-here] p:last-child", text: "Jogadores avisados há 2 min."
        assert_select "button", text: "Desfazer"
        assert_select "[data-judge-open-call]", count: 1
      end

      delete organizer_tournament_judge_mark_path(@event, JudgeMark.sole)
      center
      assert_select "[data-judge-nobody-here]", count: 0
      assert_select "[data-judge-table='3'] [data-judge-nobody]", count: 1
    end

    test "with nobody to tell the line says only that nobody is there" do
      @pods[2].event_participants.each { |entry| entry.player.update!(user: nil, guest_name: "Guest #{entry.id}") }
      nobody(@pods[2])
      center(locale: "pt")

      assert_select "[data-judge-nobody-here] p", count: 1, text: "Ninguém na mesa."
    end

    test "said by another judge meanwhile, or the result came: a sentence, and nothing changes" do
      judge = User.create!(name: "Miguel Sá", email_address: "miguel@example.com", password: "password123")
      JudgeMarks::Nobody.call(event: @event, pod: @pods[2], judge: judge)
      nobody(@pods[2])
      assert_equal "Miguel Sá already said nobody is at that table.", flash[:alert]

      nobody(@pods[0])
      assert_equal I18n.t("flash.alert.judge_mark_over"), flash[:alert]
      assert_equal 1, JudgeMark.count
      assert_equal 4, Notification.where(kind: "table_result_missing").count
    end

    test "the result takes the line away by itself" do
      nobody(@pods[2])
      Results::Apply.call(pod: @pods[2], type: "Draw")
      center

      assert_select "[data-judge-nobody-here]", count: 0
      assert_select "[data-judge-table='3'] [data-judge-nobody]", count: 0
    end

    test "a league lists only games without a result: no lists, no button" do
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      LeagueBuilder.fill_table!(league, league.event_participants.to_a)
      get organizer_league_path(league, tab: "judge")

      assert_select "[data-judge-table]", count: 1
      assert_select "[data-judge-views], [data-judge-nobody]", count: 0
    end

    test "the page asks the database no more with every table marked" do
      center
      before = queries { center }
      @pods.drop(1).each { |pod| nobody(pod) }
      center

      assert_operator queries { center }, :<=, before + 2
    end

    private

    # What each table's own foot says of the time, nil without it.
    def ends
      css_select("[data-judge-table]").map { |card| card.at_css("[data-judge-ends]")&.text&.strip }
    end

    def nobody(pod)
      post organizer_tournament_judge_marks_path(@event), params: { pod_id: pod.id, kind: "nobody" }
    end

    def center_path(**) = organizer_tournament_judge_calls_path(@event, **)
    def center(**) = get(center_path(**))

    def queries(&block)
      count = 0
      ActiveSupport::Notifications.subscribed(->(*) { count += 1 }, "sql.active_record", &block)
      count
    end
  end
end
