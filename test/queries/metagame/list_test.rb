# frozen_string_literal: true

require "test_helper"

# One tab of a Metagame page as its rows: the first twenty, the search, and each item's own place.
class MetagameListTest < ActiveSupport::TestCase
  Item = Data.define(:name)
  Person = Data.define(:real_name)
  Happening = Data.define(:name)
  Win = Data.define(:commander, :entry, :event)

  # What the list reads of Metagame::Site, without tournaments.
  class Source
    TABS = Metagame::Site::TABS

    attr_reader :commanders, :winners, :cards

    def initialize(commanders: [], winners: [], cards: [])
      @commanders = commanders
      @winners = winners
      @cards = cards
    end
  end

  test "the first tab opens by default and an unknown one is ignored" do
    assert_equal "commanders", list({}).tab
    assert_equal "commanders", list({}, tab: "nope").tab
    assert_equal "cards", list({}, tab: "cards").tab
    assert_equal %w[commanders winners cards], list({}).tabs
  end

  test "twenty rows, then all of them" do
    source = { commanders: items(23) }

    assert_equal [20, 23, true], [list(source).rows.size, list(source).size, list(source).more?]
    assert_equal [23, false], [list(source, all: true).rows.size, list(source, all: true).more?]
  end

  test "the search ignores capitals and accents, and keeps each row's own place" do
    source = { commanders: ["Kinnan", "Tivit", "Lórien Éomer"].map { |name| Item.new(name: name) } }

    found = list(source, query: "  lorien e ")
    assert_equal([[3, "Lórien Éomer"]], found.rows.map { |row| [row.place, row.item.name] })
    assert_empty list(source, query: "zzz").rows
  end

  test "a phone's curly apostrophe finds the straight one" do
    source = { commanders: [Item.new(name: "Kraum, Ludevic's Opus")] }

    assert_equal 1, list(source, query: "ludevic’s").size
  end

  test "partners are found as a phone writes them, and in either order" do
    source = { commanders: [Item.new(name: "Kraum, Ludevic's Opus / Tymna the Weaver"), Item.new(name: "Kinnan")] }

    ["Kraum / Tymna the Weaver", "tymna/kraum", "kraum /"].each do |query|
      assert_equal [1], list(source, query: query).rows.map(&:place), query
    end
  end

  test "only the first hundred letters of a search are read" do
    assert_equal 100, list({}, query: "a" * 5_000).query.size
  end

  test "a winner is found by commander, by player or by tournament" do
    win = Win.new(commander: "Tivit, Seller of Secrets", entry: Person.new(real_name: "Marta"),
                  event: Happening.new(name: "Lisbon Cup"))

    %w[tivit marta lisbon].each { |query| assert_equal 1, list({ winners: [win] }, tab: "winners", query: query).size }
    assert_equal 0, list({ winners: [win] }, tab: "winners", query: "porto").size
  end

  test "a hundred cards at most, but the search looks through them all" do
    source = { cards: items(140) }

    assert_equal 100, list(source, tab: "cards", all: true).rows.size
    assert_equal [140], list(source, tab: "cards", query: "item 140").rows.map(&:place)
  end

  private

  def items(count) = Array.new(count) { |i| Item.new(name: "Item #{i + 1}") }

  def list(source, **) = Metagame::List.new(Source.new(**source), **)
end
