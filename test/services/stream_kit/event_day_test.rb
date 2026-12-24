# frozen_string_literal: true

require "test_helper"

module StreamKit
  # A whole tournament day with a real cache, as on the server: what a stream must never show wrong.
  class EventDayTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    include StreamKitTestHelper

    setup do
      @cache = Rails.cache
      Rails.cache = ActiveSupport::Cache::MemoryStore.new
      @tournament = streamed_tournament
      @kit = stream_kit(event: @tournament)
    end

    teardown { Rails.cache = @cache }

    def fresh = Tournament.find(@tournament.id)
    def facts = Facts.for(fresh)

    def only_one_round!
      @tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    end

    # Closed as the site closes it: the last one finishes the tournament.
    def close_round!(winners) # rubocop:disable Metrics/AbcSize
      fresh.rounds.order(:number).last.pods.order(:number).zip(winners).each do |pod, winner|
        seat = pod.seatings.order(:order)[winner] if winner
        Results::Apply.call(pod: pod, type: winner ? "Win" : "Draw", winner: seat&.event_participant)
      end
      fresh.rounds.order(:number).last.update!(finished_at: Time.current)
    end

    def next_round!(started: true) # rubocop:disable Metrics/AbcSize
      if fresh.rounds.order(:number).last.finished_at.nil?
        TournamentBuilder.play_round!(@tournament,
                                      winners: { 1 => 0, 2 => 1 })
      end
      number = fresh.rounds.maximum(:number) + 1
      fresh.rounds.create!(type: SwissRound, number: number)
        .tap { |round| round.update!(published: true, started_at: (Time.current if started)) }
    end

    test "the access runs out during the last round: champion, standings and end are still there that night" do
      only_one_round!
      @kit.update!(ends_on: Time.zone.today)
      travel 1.day
      close_round!([0, 1])

      assert_predicate fresh, :finished?
      assert_predicate Kit.find(@kit.id), :usable?
      command(@kit, "show", screen: "champion")
      travel 13.hours
      assert_not Kit.find(@kit.id).usable?
    end

    test "a result corrected after the end: a question asked in the middle does not keep the old champion" do
      only_one_round!
      close_round!([0, nil])
      first = Champion.of(facts)
      entries = @tournament.event_participants.where.not(final_position: nil).order(:final_position).first(2)
      assert_equal entries.first.id, first

      EventParticipant.where(id: entries.first.id).update_all(final_position: 2) # rubocop:disable Rails/SkipsModelValidations
      EventParticipant.where(id: entries.last.id).update_all(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
      assert_equal entries.last.id, Champion.of(facts)
    end

    test "a player removed and a new Discord name are seen at once" do
      entry = @tournament.event_participants.order(:created_at).first
      identity = Identity.create!(user: entry.player.user, provider: "discord", uid: "77", name: "old_name")
      @tournament.update!(player_names: "discord")
      name = -> { Current.player_names = nil; facts[:people][entry.id][:name] } # rubocop:disable Style/Semicolon
      assert_equal "old_name", name.call
      identity.update_columns(name: "new_name") # rubocop:disable Rails/SkipsModelValidations
      assert_equal "new_name", name.call

      open = TournamentBuilder.build(players: 5, organizer: @tournament.event_organizer, state: :registration_open)
      count = -> { Facts.for(Tournament.find(open.id))[:players] }
      assert_equal 5, count.call
      open.event_participants.first.destroy!
      assert_equal 4, count.call
    end

    test "standings hidden just now never come from what was read a moment before" do
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => 1 })
      before = fresh
      assert before.rounds.any?
      Tournament.find(@tournament.id).update!(hide_standings_until_finished: true)

      assert_empty Facts.for(before)[:order]
      assert_empty facts[:order]
    end

    test "a round undone with its table on stream: its names, no other round's name or clock" do
      round = next_round!
      command(@kit, "take", number: 2)
      round.reload.destroy!
      state = live(@kit)

      assert_equal 4, state[:table][:seats].size
      assert_nil state[:event][:round]
      assert_equal "none", state[:clock][:kind]
      assert_equal 1, state[:event][:latest][:number]
    end

    test "a table chosen before a new round came out is not another round's table" do
      shown = @tournament.rounds.first.id
      next_round!

      refused = assert_raises(Command::Refused) { command(@kit, "take", number: 2, round_id: shown) }
      assert_equal "round_out", refused.message
      command(@kit, "take", number: 2, round_id: fresh.rounds.find_by(number: 2).id)
      assert_equal 2, live(@kit)[:event][:round][:number]
    end

    test "undo of a press that is not about the screen stays on the scene chosen by hand" do
      command(@kit, "take", number: 1)
      command(@kit, "show", screen: "break")
      command(@kit, "countdown", which: "break", minutes: 5)
      ObsReport.call(@kit.reload, { scene: "Table full", seq: Stage.of(@kit)["seq"], level: 4 })
      command(@kit, "undo")

      assert_equal "table", live(@kit)[:screen]
      assert_empty live(@kit)[:countdown]["break"]
      command(@kit, "undo")
      assert_equal "table", live(@kit)[:screen]
    end

    test "the next event's day is the one it has there" do
      soon = TournamentBuilder.build(players: 0, organizer: @tournament.event_organizer, state: :registration_open)
      starts = 3.hours.from_now.utc.change(hour: 1) + 1.day # the evening before, in New York
      Tournament.where(event_organizer: @tournament.event_organizer).where.not(id: soon.id).update_all(date_tba: true) # rubocop:disable Rails/SkipsModelValidations
      soon.update_columns(time_zone: "America/New_York", start_time: starts, end_time: starts + 1.day) # rubocop:disable Rails/SkipsModelValidations

      assert_equal (starts.to_date - 1).iso8601, facts[:next_event]
    end

    test "finished before its top cut: the first place is the champion, and 'after round' goes" do
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => 1 })
      assert_nil live(@kit)[:champion]
      assert_equal 1, live(@kit)[:standings][:after_round]
      fresh.update!(state: :finished)
      Tournaments::FinishTournamentJob.perform_now(fresh)
      state = live(@kit)

      assert_equal fresh.event_participants.find_by(final_position: 1).id, state[:champion][:id]
      assert_nil state[:standings][:after_round]
    end

    test "a winner given a penalty afterwards leaves no table without a name in the bar" do
      pod = @tournament.rounds.first.pods.order(:number).first
      winner = pod.seatings.order(:order).first.event_participant
      Results::Apply.call(pod: pod, type: "Win", winner: winner)
      assert_equal 1, live(@kit)[:ticker][:table]
      Result.where(event_participant: winner).update_all(type: "Penalty", updated_at: 1.second.from_now) # rubocop:disable Rails/SkipsModelValidations

      assert_nil live(@kit)[:ticker]
    end

    test "hidden standings, a private profile and a drop are announced at once" do
      told =
        lambda do |&change|
          messages = capture_broadcasts(StreamKit::Channel.broadcasting_for(@kit), &change)
          assert messages.any?, "nothing was announced"
        end
      entry = @tournament.event_participants.joins(:player).first
      told.call { fresh.update!(hide_standings_until_finished: true) }
      told.call { entry.player.user.update!(visibility: "private") }
      told.call { EventParticipant.find(entry.id).update!(dropped: true) }
    end
  end
end
