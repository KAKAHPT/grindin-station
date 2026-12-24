# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# Where two versions of a tournament part, in the players' names.
class NoInternetCompareTest < ActiveSupport::TestCase
  include NoInternetEvent

  setup do
    @event = running_event
    @site = JSON.parse(JSON.generate(NoInternet::Fingerprint.data(@event)))
    @computer = @site.deep_dup
    @names = @event.event_participants.to_h { |player| [player.id, player.name] }
    @table = @computer["rounds"].first["tables"].first
  end

  test "nothing where nothing differs" do
    assert_empty all
  end

  test "two players in each other's place" do
    was = names
    @table["seats"][0], @table["seats"][1] = @table["seats"][1], @table["seats"][0]

    assert_equal [{ "kind" => "seats", "round" => 1, "table" => 1, "site" => was, "computer" => names }], all
    assert_equal all, seats
  end

  test "a table only one side has, and who has none" do
    @computer["rounds"].first["tables"].shift
    @computer["rounds"].first["results"] = @table["seats"].index_with("Advance")

    rows = all.map { |row| row.values_at("kind", "computer") }

    assert_equal [["seats", nil], ["byes", names.sort]], rows
  end

  test "results, by who won" do
    first, second, *rest = @table["seats"]
    @site["rounds"].first["results"] = { first => "Win", second => "Penalty", **rest.index_with("Loss") }
    @computer["rounds"].first["results"] = @table["seats"].index_with("Draw")
    row = all.sole

    assert_equal ["result", 1, 1], row.values_at("kind", "round", "table")
    assert_equal({ "type" => "Win", "winner" => @names[first], "penalties" => [@names[second]] }, row["site"])
    assert_equal({ "type" => "Draw" }, row["computer"])
    assert_empty seats

    @computer["rounds"].first["results"] = {}

    assert_nil all.sole["computer"]
  end

  test "rounds, how far each is, and players" do
    player = @event.event_participants.first
    @computer["rounds"] << @computer["rounds"].first.merge("number" => 2)
    @computer["rounds"].first["closed"] = true
    @computer["players"][player.id] = { "dropped" => true, "fixed_table" => 3 }

    assert_equal [{ "kind" => "player", "player" => player.name, "site" => "playing", "computer" => "dropped" },
                  { "kind" => "fixed_table", "player" => player.name, "site" => nil, "computer" => 3 },
                  { "kind" => "only_computer", "round" => 2 },
                  { "kind" => "stage", "round" => 1, "site" => "started", "computer" => "closed" }], all
  end

  test "a long list is cut, and says so" do
    @computer["rounds"] = Array.new(NoInternet::Compare::SHOWN + 6) { |i| @computer["rounds"].first.merge("number" => i + 1) }

    assert_equal({ "kind" => "more", "count" => 5 }, all.last)
    assert_equal NoInternet::Compare::SHOWN + 1, all.size
  end

  test "somebody of another event has no name here" do
    @table["seats"][0] = running_event.event_participants.first.id

    assert_equal "?", all.first["computer"].first
  end

  private

  def compare = NoInternet::Compare.new(@event, site: @site, computer: @computer)
  def all = compare.all
  def seats = compare.seats
  def names = @table["seats"].map { |id| @names[id] }
end
