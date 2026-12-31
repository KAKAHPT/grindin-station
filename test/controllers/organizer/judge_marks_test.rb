# frozen_string_literal: true

require "test_helper"

module Organizer
  # "Watch this table" in the Judge Center: the menu, what everybody sees of it and what an old page is answered.
  class JudgeMarksTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @pod, @other = @round.pods.order(:number).to_a
      @teresa = staff("Teresa Gil", "judge")
      @miguel = staff("Miguel Sá", "judge")
      sign_in(@teresa)
    end

    test "the menu says why in three languages, and a tap is enough" do
      { "en" => ["Watch this table", "Just watching", "Slow play", "Last tables of the round", "Problem at the table"],
        "pt" => ["Ver esta mesa", "Só a ver", "Jogo lento", "Últimas mesas da ronda", "Problema na mesa"],
        "es" => ["Ver esta mesa", "Solo mirando", "Juego lento", "Últimas mesas de la ronda", "Problema en la mesa"] }
        .each do |locale, (button, *reasons)|
          center(locale: locale)
          menu = "[data-judge-table='1'] details[data-judge-watch-menu]"
          assert_select "#{menu} summary", text: button
          assert_equal(reasons, css_select("#{menu} form button").map { |item| item.text.strip })
        end
    end

    test "everybody sees who watches the table, why and since when; the judge can leave" do
      watch(reason: "slow_play")
      assert_redirected_to center_path
      travel 192.seconds, with_usec: true

      center(locale: "pt")
      assert_select "[data-judge-table='1'] [data-judge-watching]", count: 1 do
        assert_select "p", text: "Teresa Gil está a ver esta mesa"
        assert_select "p:last-child", text: "Jogo lento · 3:12"
        assert_select "button", text: "Sair da mesa"
      end
      assert_select "[data-judge-table='1'] details[data-judge-watch-menu]", count: 0
      assert_select "[data-judge-table='2'] details[data-judge-watch-menu]", count: 1
      assert_select "[data-judge=watching] p", text: "A ver a mesa 1 · 3:12"

      delete organizer_tournament_judge_mark_path(@event, JudgeMark.sole)
      center
      assert_select "[data-judge-watching]", count: 0
      assert_select "[data-judge=watching]", count: 0
    end

    test "with no reason the second line is the time alone" do
      watch
      center

      assert_select "[data-judge-watching] p:last-child", text: "0:00"
    end

    test "another judge can watch it too, and only organizers end somebody else's" do
      watch
      sign_in(@miguel)
      center
      assert_select "[data-judge-table='1'] details[data-judge-watch-menu]", count: 1
      assert_select "[data-judge-watching] button", count: 0
      delete organizer_tournament_judge_mark_path(@event, JudgeMark.sole)
      assert_equal I18n.t("flash.alert.not_allowed"), flash[:alert]
      watch
      center
      assert_select "[data-judge-table='1'] [data-judge-watching]", count: 2

      sign_in(users(:organizer_user))
      center
      assert_select "[data-judge-watching] button", count: 2
      delete organizer_tournament_judge_mark_path(@event, JudgeMark.find_by!(user: @teresa))
      assert_equal [@miguel], JudgeMark.open.map(&:user)
    end

    test "a call comes first in the judges' list, and its card shows who watches the table, without the button" do
      watch
      JudgeCalls::Open.call(event: @event, pod: @pod, reason: "Rules").acknowledge!(by: @miguel)
      center
      assert_select "[data-judge-call] [data-judge-watching]", count: 1
      assert_select "[data-judge-call] details[data-judge-watch-menu]", count: 0

      JudgeCalls::Open.call(event: @event, pod: @pod, reason: "Rules").assign!(to: @teresa)
      center
      assert_select "[data-judge=watching]", count: 0
    end

    test "an old page is answered with a sentence and changes nothing" do
      watch
      mark = JudgeMark.sole
      Results::Apply.call(pod: @pod, type: "Draw")
      center
      assert_select "[data-judge-watching], [data-judge-table='1'] details[data-judge-watch-menu]", count: 0

      watch
      assert_equal "That table is not being played any more.", flash[:alert]
      delete organizer_tournament_judge_mark_path(@event, mark)
      assert_equal "That table is not being played any more.", flash[:alert]
      assert_nil mark.reload.ended_at

      @round.reload.destroy!
      watch
      assert_equal I18n.t("flash.alert.table_gone"), flash[:alert]
      delete organizer_tournament_judge_mark_path(@event, mark)
      assert_equal "That was already undone.", flash[:alert]
      assert_redirected_to center_path
    end

    test "with the Judge Center off nothing is kept" do
      @event.update!(judge_center_enabled: false)
      watch

      assert_equal I18n.t("flash.alert.judge_center_off"), flash[:alert]
      assert_equal 0, JudgeMark.count
    end

    test "another event's table and mark are not found, and a scorekeeper or a player gets nowhere" do
      other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      pod = other.rounds.create!(type: SwissRound, number: 1).tap { |round| round.update!(published: true) }.pods.first
      mark = JudgeMarks::Watch.call(event: other, pod: pod, judge: users(:organizer_user))
      watch(pod: pod)
      assert_response :not_found
      delete organizer_tournament_judge_mark_path(@event, mark)
      assert_response :not_found

      sign_in(staff("Score", "scorekeeper"))
      watch
      assert_equal I18n.t("flash.alert.not_allowed"), flash[:alert]
      assert_equal [mark], JudgeMark.open.to_a
    end

    test "a league's games are watched from its Judge Center tab, by the game's number" do
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      pod = LeagueBuilder.fill_table!(league, league.event_participants.to_a)
      EventStaff.create!(event: league, user: @teresa, role: "judge")
      post organizer_league_judge_marks_path(league), params: { pod_id: pod.id, reason: "problem" }
      assert_redirected_to organizer_league_path(league, tab: "judge")

      get organizer_league_path(league, tab: "judge", locale: "pt")
      assert_select "[data-judge-table] [data-judge-watching] p", text: "Teresa Gil está a ver esta mesa"
      assert_select "[data-judge=watching] p", text: "A ver o jogo 1 · 0:00"
      delete organizer_league_judge_mark_path(league, JudgeMark.sole)
      assert_empty JudgeMark.open
    end

    private

    def staff(name, role)
      User.create!(name: name, email_address: "#{SecureRandom.hex(4)}@example.com", password: "password123")
        .tap { |user| EventStaff.create!(event: @event, user: user, role: role) }
    end

    def sign_in(user)
      delete session_path
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def watch(pod: @pod, reason: nil)
      post organizer_tournament_judge_marks_path(@event), params: { pod_id: pod.id, reason: reason }.compact
    end

    def center_path(**) = organizer_tournament_judge_calls_path(@event, **)
    def center(**) = get(center_path(**))
  end
end
