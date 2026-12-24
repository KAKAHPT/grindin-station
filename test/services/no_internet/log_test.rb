# frozen_string_literal: true

require "test_helper"

# What the site accepts from a computer: this shape and nothing else.
class NoInternetLogTest < ActiveSupport::TestCase
  EVENT = SecureRandom.uuid
  PLAYER = SecureRandom.uuid
  A, B, C = %w[a b c].map { |letter| letter * 64 }

  test "a good list is read" do
    log = read(good)

    assert_equal [2, C, [A, B, C]], [log.size, log.end, log.fingerprints]
  end

  test "an empty list ends as it began" do
    assert_equal A, read(good.merge("actions" => [], "end" => A)).end
    refused("end", good.merge("actions" => []))
  end

  test "every field is asked for, and no other" do
    good.each_key { |key| refused("log", good.except(key)) }
    refused("log", good.merge("points" => 7))
    refused("action", with_action("do" => "publish", "round" => 1, "table" => 2))
    refused("action", with_action("do" => "publish"))
    refused("do", with_action("do" => "destroy", "round" => 1))
    refused("do", with_action("do" => ["publish"], "round" => 1))
    ["", nil, [], "x", 3].each { |body| refused("log", body) }
  end

  test "every field has its kind" do
    { "version" => 2, "event_id" => SecureRandom.uuid, "log_id" => "1", "laptop" => nil, "engine" => "x",
      "base" => A.upcase, "clock" => "0" }
      .each do |key, value|
      refused(key, good.merge(key => value))
    end
    refused("clock", good.merge("clock" => 10**20))
    refused("actions", good.merge("actions" => { "0" => {} }))
    refused("round", with_action("do" => "publish", "round" => "1"))
    refused("round", with_action("do" => "publish", "round" => 0))
    refused("at", with_action("do" => "cut", "at" => "yesterday"))
    refused("at", with_action("do" => "cut", "at" => 5))
    refused("fingerprint", with_action("do" => "cut", "fingerprint" => nil))
    refused("player", with_action("do" => "drop", "player" => "1 OR 1"))
    refused("reason", with_action("do" => "drop", "player" => PLAYER, "reason" => "cheater"))
    refused("type", with_action("do" => "result", "round" => 1, "table" => 1, "type" => "Penalty", "winner" => PLAYER))
    refused("winner", with_action("do" => "result", "round" => 1, "table" => 1, "type" => "Win"))
    refused("winner", with_action("do" => "result", "round" => 1, "table" => 1, "type" => "Draw", "winner" => PLAYER))
  end

  test "numbered from 1 with none missing, and never too long" do
    refused("n", good.merge("actions" => good["actions"].reverse))
    refused("actions", good.merge("actions" => [good["actions"].first] * (NoInternet::Log::MAX_ACTIONS + 1)))
  end

  test "hours by the site's clock, in order and never in the future" do
    freeze_time
    now = Time.current
    list =
      [2.hours.ago, 1.hour.ago, 90.minutes.ago, 1.hour.from_now].map.with_index(1) do |time, number|
        { "n" => number, "do" => "publish", "round" => 1, "at" => (time - 365.days).iso8601(3), "fingerprint" => B }
      end
    log = read(good.merge("actions" => list, "end" => B, "clock" => 365.days.in_milliseconds.to_i))

    [2.hours.ago, 1.hour.ago, 1.hour.ago, now].zip(log.times(from: 3.hours.ago)) do |want, time|
      assert_in_delta want, time, 1
    end
    assert_in_delta 30.minutes.ago, log.times(from: 30.minutes.ago).first, 1
  end

  test "the same list is known again, whatever the clock said when it was sent" do
    assert_equal read(good).digest, read(good.merge("clock" => 40)).digest
    assert_not_equal read(good).digest, read(good.merge("base" => B)).digest
  end

  private

  def good
    { "version" => 1, "log_id" => PLAYER, "event_id" => EVENT, "laptop" => PLAYER, "engine" => A, "base" => A,
      "clock" => 0,
      "actions" => [{ "n" => 1, "do" => "publish", "round" => 1, "at" => "2026-12-24T15:42:00Z", "fingerprint" => B },
                    { "n" => 2, "do" => "result", "round" => 1, "table" => 3, "type" => "Win", "winner" => PLAYER,
                      "at" => "2026-12-24T15:43:00.000Z", "fingerprint" => C }], "end" => C }
  end

  def with_action(action)
    good.merge("actions" => [{ "n" => 1, "at" => "2026-12-24T15:42:00Z", "fingerprint" => C, **action }])
  end

  def read(data) = NoInternet::Log.new(data, event_id: EVENT)
  def refused(what, data) = assert_equal(what, assert_raises(NoInternet::Shape::Invalid) { read(data) }.message)
end
