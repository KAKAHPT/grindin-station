# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# How the tournament ended on the computer, as the site reads it: a shape first, then the rules of a tournament.
class NoInternetPlayedTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
  include NoInternetEvent

  setup do
    @event = running_event(players: 9)
    @played = played_without_internet(@event, seed: 3)["played"]
  end

  test "what the computer really played can be written" do
    assert_nil problem(@played)
    assert_equal 4, rounds.size, "three swiss rounds and the final, still open"
  end

  test "its order does not matter, its code does" do
    mixed = @played.merge("players" => @played["players"].to_a.reverse.to_h, "rounds" => rounds.reverse)
    code = NoInternet::Fingerprint.digest(@played)

    assert_equal @played, NoInternet::Played.new(mixed, code: code).data
    assert_raises(NoInternet::Shape::Invalid) { NoInternet::Played.new(@played, code: "0" * 64) }
  end

  test "another shape is refused" do
    { "played" => ->(all) { all["points"] = {} }, "played event" => ->(all) { all["event"].delete("seed") },
      "player" => ->(all) { all["players"][SecureRandom.uuid] = { "dropped" => false } },
      "fixed_table" => ->(all) { all["players"].values.first["fixed_table"] = 2**31 },
      "dropped" => ->(all) { all["players"].values.first["dropped"] = "no" },
      "round" => ->(all) { all["rounds"].first["winner"] = 1 },
      "round type" => ->(all) { all["rounds"].first["type"] = "Object" },
      "table size" => ->(all) { table(all)["size"] = 90 }, "seat" => ->(all) { table(all)["seats"][0] = 5 },
      "seats" => ->(all) { table(all)["seats"] *= 2 },
      "result" => ->(all) { all["rounds"].first["results"].transform_values! { "Champion" } } }
      .each do |what, change|
        copy = @played.deep_dup.tap(&change)
        error = assert_raises(NoInternet::Shape::Invalid, what) { NoInternet::Played.new(copy, code: "0" * 64) }

        assert_equal what, error.message
      end
  end

  test "a tournament the rules do not allow is not written" do
    stranger = running_event.event_participants.first.id
    { "settings" => [->(all) { all["event"]["points_win"] = 100 }, ->(all) { all["event"]["seed"] = 1 }],
      "players" => [->(all) { all["players"][stranger] = { "dropped" => false, "fixed_table" => nil } },
                    ->(all) { all["players"].shift },
                    ->(all) { all["players"].each_value { |player| player["fixed_table"] = 1 } }],
      "rounds" => [->(all) { all["rounds"].clear }, ->(all) { all["rounds"].delete_at(1) },
                   ->(all) { all["event"]["state"] = "swiss" }, ->(all) { all["event"]["state"] = "finished" },
                   ->(all) { all["rounds"].first["closed"] = false }, ->(all) { all["rounds"].last["closed"] = true },
                   ->(all) { all["rounds"].first["type"] = "SingleEliminationRound" },
                   ->(all) { all["rounds"] << all["rounds"].last.merge("number" => 5) }],
      "tables" => [->(all) { table(all)["seats"].reverse!.pop },
                   ->(all) { table(all)["seats"][0] = all["rounds"].first["tables"].last["seats"][0] },
                   ->(all) { table(all)["seats"][0] = stranger }, ->(all) { table(all)["number"] = 7 },
                   ->(all) { all["rounds"].first["tables"].clear },
                   ->(all) { all["rounds"].first["results"].shift },
                   ->(all) { all["rounds"].first["results"].transform_values! { "Win" } },
                   ->(all) { all["rounds"].first["results"].transform_values! { "Loss" } },
                   ->(all) { all["rounds"].first["results"].transform_values! { "Advance" } },
                   ->(all) { all["rounds"].last["results"].transform_values! { "Advance" } }] }
      .each do |reason, changes|
        changes.each_with_index do |change, i|
          assert_equal reason, problem(@played.deep_dup.tap(&change)), "#{reason} #{i + 1}"
        end
      end
  end

  test "an event that is over, canceled or not a tournament of this kind is not written over" do
    { finished: "finished", canceled: "canceled" }.each do |state, reason|
      @event.update_columns(state: Tournament.states[state]) # rubocop:disable Rails/SkipsModelValidations
      assert_equal reason, problem(@played)
    end
  end

  test "a penalty takes the place of a win, a draw or a loss" do
    seats = table(@played)["seats"]
    [%w[Penalty Win Loss Loss], %w[Penalty Draw Draw Draw], %w[Penalty Loss Loss Loss]].each do |types|
      played = @played.deep_dup
      played["rounds"].first["results"].merge!(seats.zip(types).to_h)

      assert_nil problem(played), types.to_s
    end
  end

  test "a cut round already made keeps its players when the one before is corrected" do
    computer = NoInternetComputer.new(running_event(players: 18, rounds: 1, cut: 16), seed: 1)
    computer.play(limit: 1) until computer.round["number"] == 3
    computer.act("do" => "publish", "round" => 3)
    first = computer.state["rounds"][1]["tables"].first
    loser = first["seats"].find { |seat| seat["result"] == "Eliminated" }

    assert computer.act("do" => "result", "round" => 2, "table" => first["number"], "type" => "Win",
                        "winner" => loser["player"])
    assert_can_be_written(computer)
  end

  test "a cut with hardly anyone left has empty tables, and a round made again with nobody has one without places" do
    computer = NoInternetComputer.new(running_event(players: 18, rounds: 2, cut: 16), seed: 1)
    computer.play(limit: 1) until computer.state["step"] == "cut"
    ids = computer.state["players"].keys
    ids.drop(1).each { |id| computer.act("do" => "drop", "player" => id) }
    computer.act("do" => "cut")

    assert_equal [1, 0, 0, 0], computer.round["tables"].map { |table| table["seats"].size }.sort.reverse
    assert_can_be_written(computer)

    computer = NoInternetComputer.new(@event = running_event(players: 4), seed: 1)
    computer.play(limit: 1) until computer.round["number"] == 2
    computer.state["players"].each_key { |id| computer.act("do" => "drop", "player" => id) }

    assert_equal([[0, 0]], computer.round["tables"].map { |table| [table["size"], table["seats"].size] })
    assert_can_be_written(computer)
  end

  private

  # Over a site that went another way meanwhile.
  def assert_can_be_written(computer) # rubocop:disable Metrics/AbcSize
    body = computer.body
    computer.off!
    event = Tournament.find(body["log"]["event_id"])
    event.event_participants.order(:id).last.then { |entry| Registrations::Drop.call(participant: entry, by: nil) }
    log = NoInternet::Log.new(body["log"], event_id: event.id)
    played = NoInternet::Played.new(body["played"], code: log.end)

    assert_nil played.problem(event, NoInternet::Fingerprint.data(event))
    NoInternet::KeepAsPlayed.new(event.id, log: log, played: played, by: nil, seen: fingerprint(event)).call { nil }

    assert_equal log.end, fingerprint(event)
  end

  def rounds = @played["rounds"]
  def table(all) = all["rounds"].first["tables"].first

  # Signed as the computer would, whatever is in it.
  def problem(data)
    ordered = NoInternet::Played.allocate.send(:put_in_order, data)
    NoInternet::Played.new(ordered, code: NoInternet::Fingerprint.digest(ordered)).problem(@event, NoInternet::Fingerprint.data(@event))
  end
end
