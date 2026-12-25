# frozen_string_literal: true

require "test_helper"

module Play
  # What the players of a small private event ran into in the night of tests of 2026-12-25.
  class SmallEventsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include ActiveJob::TestHelper

    %w[match_loss disqualification].each do |penalty|
      test "a player with a #{penalty} is not offered I won and cannot report it" do
        round = playing
        pod = round.pods.first
        first, second = pod.seatings.order(:order).map(&:event_participant)
        Infraction.create!(event: @event, pod: pod, player: first.player, kind: "unsporting_conduct",
                           category: "cheating", penalty: penalty, description: "x")
        enter(first)
        get play_me_path(@event.slug)

        # A disqualified player is out of the tournament: no table page at all (owner, 2026-12-25).
        assert_select "[data-report-buttons] button", count: penalty == "match_loss" ? 1 : 0, text: I18n.t("play.draw")
        post play_pod_report_path(@event.slug, pod), params: { type: "Win", winner_id: first.id }
        assert_equal I18n.t("results.not_allowed.winner_penalised"), flash[:alert] if penalty == "match_loss"
        assert_instance_of Penalty, Result.current.find_by(round: round, event_participant: first)
        enter(second)
        post play_pod_report_path(@event.slug, pod), params: { type: "Win", winner_id: second.id }
        assert_predicate pod.reload, :finished?
      end
    end

    { "Win" => "leagues.tables.won", "Draw" => "leagues.tables.draw" }.each do |type, words|
      test "who confirms a #{type} reads what was reported" do
        pod = playing(result_confirmation: "one").pods.first
        first, second = pod.seatings.order(:order).map(&:event_participant)
        enter(first)
        post play_pod_report_path(@event.slug, pod), params: { type: type, winner_id: first.id }
        enter(second)
        get play_me_path(@event.slug)

        assert_select "[data-reported-result]",
                      text: I18n.t("leagues.tables.reported", result: I18n.t(words, name: first.name))
      end
    end

    test "with everybody confirming, a table of three closes with the third" do
      pod = playing(players: 7, result_confirmation: "all").pods.find { |table| table.seatings.size == 3 }
      seated = pod.seatings.order(:order).map(&:event_participant)
      enter(seated.first)
      post play_pod_report_path(@event.slug, pod), params: { type: "Win", winner_id: seated.first.id }
      seated.drop(1).each do |player|
        enter(player)
        post play_pod_confirm_path(@event.slug, pod)
      end

      assert_predicate pod.reload, :finished?
    end

    test "a finalist contests a wrong report while the final is open, and My table closes with the round" do
      round = playing(swiss_rounds_count: 1, top_cut_size: 4)
      finish(round)
      @event.reload.update!(state: :single_elimination)
      final = @event.reload.rounds.max_by(&:number)
      final.update!(published: true, started_at: Time.current)
      winner, loser = final.pods.first.seatings.order(:order).map(&:event_participant)
      Results::Apply.call(pod: final.pods.first, type: "Win", winner: winner)
      enter(loser)
      post play_pod_contest_path(@event.slug, final.pods.first), params: { reason: "Foi outra pessoa" }

      assert_predicate final.pods.first.reload, :disputed?
      assert JudgeCall.exists?(pod: final.pods.first)
      final.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      assert_not_predicate EventParticipant.find(loser.id), :my_table_open?
    end

    test "a round out but not started says it waits to start" do
      round = playing
      round.update!(started_at: nil)
      enter(round.pods.first.seatings.first.event_participant)
      get play_me_path(@event.slug)

      assert_select "[data-report-status]", text: I18n.t("rounds.status.waiting")
    end

    test "Drop after the event is over changes nothing" do
      playing
      @event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
      player = @event.event_participants.first
      enter(player)
      delete tournament_event_participant_path(@event, player)

      assert_equal I18n.t("flash.alert.event_finished"), flash[:alert]
      assert_not_predicate player.reload, :dropped?
    end

    test "a registered player's event page follows the event from registration on; a visitor's does not" do
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                       state: :registration_open)
      get play_event_path(@event.slug)

      assert_not_includes streams, LiveBroadcasts.rounds_stream(@event.id, :en)
      enter(@event.event_participants.first)
      get play_event_path(@event.slug)
      assert_includes streams, LiveBroadcasts.rounds_stream(@event.id, :en)
    end

    test "the plain clock of the untimed final counts up, as the other clocks do" do
      playing(swiss_rounds_count: 1, top_cut_size: 4)
      finish(@event.rounds.sole)
      @event.reload.update!(state: :single_elimination)
      @event.reload.rounds.max_by(&:number).update!(published: true, started_at: 5.minutes.ago)
      get play_timer_path(@event.slug)

      assert_select ".clock[data-controller=round-timer]", text: "05:00"
    end

    test "the screen and the clock of an unlisted event ask search engines to stay out" do
      playing
      @event.update!(unlisted: true)
      [play_timer_path(@event.slug), play_screen_path(@event.slug)].each do |path|
        get path
        assert_select "meta[name=robots][content=noindex]"
      end
    end

    private

    def playing(players: 8, **settings)
      @event = TournamentBuilder.build(players: players, organizer: event_organizers(:standard_organizer),
                                       state: :registration_closed)
      @event.update!({ self_report_enabled: true, swiss_rounds_count: 3, top_cut_size: 0 }.merge(settings))
      @event.update!(state: :swiss)
      @event.reload.rounds.sole.tap { |round| round.update!(published: true, started_at: Time.current) }
    end

    def finish(round)
      round.pods.each { |pod| Results::Apply.call(pod: pod, type: "Win", winner: pod.seatings.min_by(&:order).event_participant) }
      Round.find(round.id).close!
    end

    def enter(participant)
      reset!
      user = participant.player.user
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def streams
      css_select("turbo-cable-stream-source").map do |source|
        Turbo.signed_stream_verifier.verified(source["signed-stream-name"])
      end
    end
  end
end
