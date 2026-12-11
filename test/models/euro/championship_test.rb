# frozen_string_literal: true

require "test_helper"

module Euro
  class ChampionshipTest < ActiveSupport::TestCase
    test "current creates the one championship and then reuses it" do
      first = Championship.current

      assert_predicate first, :persisted?
      assert_equal 0, first.seats
      assert_equal first, Championship.current
      assert_equal 1, Championship.count
    end

    test "the Final cannot end before it starts and the seats are never negative" do
      championship = Championship.current

      assert_not championship.update(starts_on: Date.new(2028, 6, 4), ends_on: Date.new(2028, 6, 3))
      assert championship.errors.added?(:ends_on, :before_start)
      assert_not championship.update(starts_on: nil, ends_on: nil, seats: -1)
    end

    test "at most nine background photos, pictures only" do
      championship = Championship.new(name: "x", seats: 0)
      picture = -> { { io: file_fixture("cover1.jpg").open, filename: "p.jpg", content_type: "image/jpeg" } }
      9.times { championship.photos.attach(picture.call) }
      assert_predicate championship, :valid?

      championship.photos.attach(picture.call)
      assert_not championship.valid?
      assert championship.errors.added?(:photos, :too_many, count: 9)

      other = Championship.new(name: "x", seats: 0)
      other.banner.attach(io: StringIO.new("text"), filename: "a.txt", content_type: "text/plain")
      assert_not other.valid?
      assert other.errors.added?(:banner, :content_type)
    end

    test "the schedule keeps only days with a date and drops empty lines" do
      championship = Championship.current
      championship.update!(schedule: [{ "day" => "2028-06-03", "title" => "Day 1", "lines" => ["09:00 Doors", ""] },
                                      { "day" => "", "title" => "Nothing", "lines" => [] }])

      assert_equal [{ "day" => "2028-06-03", "title" => "Day 1", "lines" => ["09:00 Doors"] }], championship.schedule
    end
  end
end
