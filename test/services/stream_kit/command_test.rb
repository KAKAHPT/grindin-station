# frozen_string_literal: true

require "test_helper"

module StreamKit
  class CommandTest < ActiveSupport::TestCase
    include StreamKitTestHelper

    setup do
      @tournament = streamed_tournament
      @kit = stream_kit(event: @tournament)
      @table = @tournament.rounds.first.pods.order(:number).first
      @seats = @table.seatings.order(:order).pluck(:event_participant_id)
    end

    test "a table goes on stream with its players, life hidden and at 40" do
      command(@kit, "take", number: @table.number)
      state = live(@kit)

      assert_equal ["table", "full"], state.values_at(:screen, :layout)
      assert_equal @seats, state[:table][:seats].pluck(:id)
      assert_equal [40], state[:table][:seats].pluck(:life).uniq
      assert_not state[:table][:life_on]
    end

    test "life goes up and down without an order number, and the same table keeps it" do
      command(@kit, "take", number: @table.number)
      command(@kit, "life_on", on: true)
      2.times { Command.call(@kit.reload, "life", { id: @seats.first, by: -3 }) }
      command(@kit, "take", number: @table.number)

      assert_equal 34, live(@kit)[:table][:seats].first[:life]
      assert live(@kit)[:table][:life_on]
      command(@kit, "take", number: @table.number + 1)

      assert_not live(@kit)[:table][:life_on]
    end

    test "the second of two presses made at the same time is refused, and nothing is lost" do
      rev = Stage.of(@kit)["rev"]
      Command.call(@kit, "take", { rev: rev, number: 1 })

      assert_raises(Command::Stale) { Command.call(@kit.reload, "show", { rev: rev, screen: "end" }) }
      assert_equal "table", live(@kit)[:screen]
    end

    test "undo goes back one press at a time, life of the same table kept" do
      command(@kit, "take", number: 1)
      command(@kit, "show", screen: "end")
      Command.call(@kit.reload, "life", { id: @seats.first, by: -5 })
      command(@kit, "undo")

      assert_equal ["table", 35], [live(@kit)[:screen], live(@kit)[:table][:seats].first[:life]]
      command(@kit, "undo")
      assert_equal "starting", live(@kit)[:screen]
      assert_raises(Command::Refused) { command(@kit, "undo") }
    end

    test "a screen with nothing to show never goes on stream" do
      { "table" => "no_table", "cut" => "no_cut", "champion" => "no_champion", "cameras" => "screen", "x" => "screen" }
        .each { |screen, reason| assert_equal reason, assert_raises(Command::Refused) { command(@kit, "show", screen: screen) }.message }
      @tournament.update!(hide_standings_until_finished: true)
      assert_equal "no_standings", assert_raises(Command::Refused) {
        command(@kit, "show", screen: "standings")
      }.message
    end

    test "someone who is not at the table has no life there, and an unknown command does nothing" do
      command(@kit, "take", number: 1)
      stranger = @tournament.event_participants.where.not(id: @seats).first

      assert_raises(Command::Refused) { Command.call(@kit.reload, "life", { id: stranger.id, by: 1 }) }
      assert_raises(Command::Refused) { command(@kit, "save", number: 1) }
    end

    test "a corrected name is only for this stream, and an impossible country is left out" do
      command(@kit, "take", number: 1)
      command(@kit, "edit", id: @seats.first, name: " New  name ", country: "zz", commander: "Kinnan")
      seat = live(@kit)[:table][:seats].first

      assert_equal ["New name", nil, "Kinnan"], seat.values_at(:name, :country, :commander)
      assert_not_equal "New name", EventParticipant.find(@seats.first).name
      command(@kit, "edit", id: @seats.first)
      assert_not_equal "New name", live(@kit)[:table][:seats].first[:name]
    end

    test "a minute less with no countdown set changes nothing" do
      command(@kit, "countdown", which: "break", add: -1)
      assert_empty Stage.of(@kit)["break"]
    end

    test "countdowns start, move, stop and go on" do
      freeze_time do
        command(@kit, "countdown", which: "break", minutes: 10)
        command(@kit, "countdown", which: "break", add: 1)
        assert_equal StreamKit.ms(11.minutes.from_now), live(@kit)[:countdown]["break"]["ends_at"]
        command(@kit, "countdown", which: "break", stop: true)
        assert_equal 11 * 60_000, live(@kit)[:countdown]["break"]["left"]
        command(@kit, "countdown", which: "break", add: -1)
        command(@kit, "countdown", which: "break", start: true)
        assert_equal StreamKit.ms(10.minutes.from_now), live(@kit)[:countdown]["break"]["ends_at"]
      end
    end

    test "a caster more or less, while they are on stream, changes the scene; a name does not" do
      command(@kit, "show", screen: "casters")
      seq = Stage.of(@kit)["seq"]
      command(@kit, "casters", casters: [{ name: "Ana" }])
      assert_equal seq, Stage.of(@kit)["seq"]
      command(@kit, "casters", casters: [{ name: "Ana" }, { name: "Rui" }])
      assert_equal seq + 1, Stage.of(@kit)["seq"]
    end

    test "hiding the graphics and showing them again comes back to the same screen" do
      command(@kit, "take", number: 1)
      command(@kit, "hide", on: true)
      assert_equal "cameras", live(@kit)[:screen]
      command(@kit, "hide", on: false)
      assert_equal "table", live(@kit)[:screen]
    end
  end
end
