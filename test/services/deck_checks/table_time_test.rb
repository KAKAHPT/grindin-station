# frozen_string_literal: true

require "test_helper"

module DeckChecks
  # The extra time a deck check gives its table: when it is offered, and given once under the table's lock.
  class TableTimeTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @pod = @round.pods.order(:number).first
      @participant = @pod.event_participants.first
      @judge = users(:organizer_user)
    end

    test "it is offered at a table being played, before its round starts too, with four more minutes" do
      assert_predicate table_time, :offered?
      assert_equal [4, 0], [table_time.extra, table_time.given]

      @round.update!(started_at: nil)
      assert_predicate table_time, :offered?
    end

    test "it is not offered without a table, with a result, nor once the round is over or while it is not out" do
      assert_not TableTime.new(nil).offered?
      @round.update_columns(published: false) # rubocop:disable Rails/SkipsModelValidations
      assert_not table_time.offered?
      @round.update_columns(published: true, finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      assert_not table_time.offered?
      @round.update_columns(finished_at: nil) # rubocop:disable Rails/SkipsModelValidations
      Results::Apply.call(pod: @pod, type: "Win", winner: @participant)
      assert_not table_time.offered?
    end

    test "a final has no clock, so no time to give" do
      final = @event.rounds.create!(type: SwissRound, number: 9)
      final.update_columns(type: "SingleEliminationRound", published: true) # rubocop:disable Rails/SkipsModelValidations
      @event.update_columns(swiss_rounds_count: 8, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      round = Round.find(final.id)

      assert_nil round.duration
      assert_not TableTime.new(round.pods.first).offered?
    end

    test "a league's game gets four more minutes, a 1v1 match three" do
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      pod = LeagueBuilder.fill_table!(league, league.event_participants.to_a)
      assert_equal [true, 4], [TableTime.new(pod).offered?, TableTime.new(pod).extra]

      duel = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     format: "one_v_one")
      match = duel.rounds.create!(type: SwissRound, number: 1).tap { |round| round.update!(published: true) }.pods.first
      assert_equal [true, 3], [TableTime.new(match).offered?, TableTime.new(match).extra]
    end

    test "the minutes go to the table with the check" do
      @pod.update!(extra_time: 5)
      check = record(minutes: "13", known: 0)

      assert_equal [13, nil], [check.time_given, check.no_time]
      assert_equal 18, @pod.reload.extra_time
      assert_equal 13, TableTime.new(@pod).given
      assert_equal 13, AuditEvent.where(action: "deck_check_recorded").sole.data["time_given"]
    end

    test "a second check of the table gives nothing when its form did not know of the first" do
      record(minutes: "13", known: 0)
      second = record(minutes: "9", known: 0, participant: @pod.event_participants.second)

      assert_equal [nil, :had_time], [second.time_given, second.no_time]
      assert_equal 13, @pod.reload.extra_time
    end

    test "a judge who saw it and turned the switch on gives more" do
      record(minutes: "13", known: 0)
      second = record(minutes: "6", known: 13)

      assert_equal 6, second.time_given
      assert_equal 19, @pod.reload.extra_time
    end

    test "a table that finished meanwhile keeps the check and gets no time" do
      stale = Pod.find(@pod.id).tap(&:finished?)
      Results::Apply.call(pod: @pod, type: "Win", winner: @participant)
      check = record(minutes: "13", known: 0, pod: stale)

      assert_equal [nil, :over], [check.time_given, check.no_time]
      assert_equal 0, @pod.reload.extra_time
    end

    test "a table gone meanwhile keeps the check about the player" do
      stale = Pod.find(@pod.id)
      @round.reload.destroy!
      check = record(minutes: "13", known: 0, pod: stale)

      assert_equal [nil, :over, stale.number], [check.pod, check.no_time, check.table_number]
    end

    test "minutes out of 1 to 60 are refused and nothing is saved" do
      ["0", "-3", "61", "4.5", "abc", "", nil].each do |typed|
        error = assert_raises(ActiveRecord::RecordInvalid, typed.inspect) { record(minutes: typed, known: 0) }
        assert error.record.errors.include?(:time_given), typed.inspect
      end
      assert_equal [0, 0], [DeckCheck.count, @pod.reload.extra_time]
      assert_equal 60, record(minutes: "60", known: 0).time_given
    end

    test "a check that does not give time gives none, a problem too" do
      check = Record.call(event: @event, judge: @judge, participant: @participant, pod: @pod, outcome: "problem",
                          body: "99 cards", started_at: nil)

      assert_equal [nil, nil, 0], [check.time_given, check.no_time, @pod.reload.extra_time]
    end

    private

    def table_time = TableTime.new(Pod.find(@pod.id))

    def record(minutes:, known:, participant: @participant, pod: @pod)
      Record.call(event: @event, judge: @judge, participant: participant, pod: pod, outcome: "ok", body: nil,
                  started_at: nil, time: { minutes: minutes, known: known })
    end
  end
end
