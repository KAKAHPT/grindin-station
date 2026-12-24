# frozen_string_literal: true

require "test_helper"
require_relative "afternoon"

# THE GATE of emergency mode: the laptop (offline/engine.rb, a bare Ruby process) must make the same tables, seats,
# byes and standings as the site. Tournaments are played at random through the site's own services and again by the
# engine, and compared after every action. Whoever changes the pairing, the seats, the points, the standings or the
# cut is told here when the laptop would no longer follow.
#   OFFLINE_SEED=20261224003 bin/rails test test/offline/engine_equals_site_test.rb   plays that one tournament
class EngineEqualsSiteTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one test per hard case
  # A size, a way of pairing, an uneven field and a cut each: always the same. The big ones play fewer rounds.
  FIXED = [
    [4, "swiss", "pods_of_three", 0], [5, "swiss", "byes", 0], [6, "power", "pods_of_three", 4],
    [7, "random", "byes", 4], [11, "swiss", "pods_of_three", 4], [13, "power", "byes", 10],
    [15, "random", "pods_of_three", 13], [18, "swiss", "byes", 13], [22, "swiss", "pods_of_three", 16],
    [29, "power", "pods_of_three", 16], [34, "random", "byes", 10], [43, "swiss", "byes", 40],
    [57, "swiss", "pods_of_three", 16], [70, "swiss", "byes", 40]
  ].freeze
  SALTS = [4, 7000].freeze
  # And others every day, as many as fit.
  DAILY_SECONDS = 6

  setup { @organizer = event_organizers(:standard_organizer) }

  FIXED.each_with_index do |(players, mode, uneven, cut), i|
    test "#{players} players, #{mode}, #{uneven}, cut of #{cut}: the laptop pairs as the site" do
      assert_same Offline::Afternoon.new(1000 + i, organizer: @organizer, players: players, pairing_mode: mode,
                                                   uneven_field: uneven, top_cut_size: cut,
                                                   **(players > 40 ? { swiss_rounds_count: 3 } : {}))
    end
  end

  test "today's tournaments: the laptop pairs as the site" do
    stop = now + DAILY_SECONDS
    seed = ENV.fetch("OFFLINE_SEED") { Time.current.strftime("%Y%m%d000") }.to_i
    loop do
      assert_same Offline::Afternoon.new(seed, organizer: @organizer)
      break if ENV["OFFLINE_SEED"] || now > stop

      seed += 1
    end
  end

  test "full ties, all the way to the last draw" do
    seed = 41
    # Players whose last tiebreak (EventParticipant#tiebreak_salt) is one of two numbers, in an event of draws only.
    random = Random.new(1)
    salt = ->(id) { Digest::MD5.hexdigest("#{seed}-#{id}").to_i(16) % 10_000 }
    tied = -> { (1..).lazy.map { random.uuid }.find { |id| salt.call(id).in?(SALTS) } }
    %w[swiss power random].each_with_index do |mode, i|
      assert_same Offline::Afternoon.new(2000 + i, organizer: @organizer, players: 11, seed: seed, ids: tied,
                                                   pairing_mode: mode, top_cut_size: 4, rates: { draw: 1 })
    end
  end

  test "a cut with byes: free players drop, come back, and the round is made again" do
    { 10 => 12, 13 => 15, 40 => 42 }.each { |cut, players| assert_same cut_with_byes(cut, players), play: false }
  end

  test "hardly anyone stays" do
    afternoon = Offline::Afternoon.new(2200, organizer: @organizer, players: 17, swiss_rounds_count: 1,
                                             top_cut_size: 16)
    play_to_the_cut(afternoon) { afternoon.drop! while afternoon.playing.size > 2 }
    play_round(afternoon)
    assert_same afternoon, play: false
    assert_same Offline::Afternoon.new(2201, organizer: @organizer, players: 26, rates: { drop: 0.7 })
  end

  test "time called on a table made without internet, which plays on" do
    afternoon = Offline::Afternoon.new(2300, organizer: @organizer, players: 18, swiss_rounds_count: 1,
                                             top_cut_size: 16, top_cut_timeout_rule: "replay", rates: { time: 0 })
    play_to_the_cut(afternoon)
    afternoon.publish!
    assert afternoon.act("time_called", round: 2, table: 1)
    assert_not afternoon.act("time_called", round: 2, table: 1), "once per table"
    assert_operator afternoon.tables.first.extra_time, :>, 0
    afternoon.results!
    afternoon.close!
    assert_same afternoon, play: false
  end

  # Would it notice? The same tournament, with one thing wrong each time.
  FAULTS = {
    "a tiebreaker of the site another way" => ["models/event_participant", "% 10_000", "% 9_000"],
    "the seats dealt another way" => ["services/tournaments/player_sorter", "[counts[seat], seat]",
                                      "[-counts[seat], seat]"],
    "an open round already scored" => ["engine", "result.superseded_by_id.nil? && result.round.finished_at",
                                       "result.superseded_by_id.nil?"],
    "a program that fails" => ["engine", "rules.close(round = round(action))", "rules.closed(round = round(action))"]
  }.freeze

  test "it notices a laptop that goes another way" do
    afternoon = Offline::Afternoon.new(2400, organizer: @organizer, players: 14, pairing_mode: "swiss",
                                             uneven_field: "pods_of_three", swiss_rounds_count: 4, top_cut_size: 4)
    afternoon.play!
    assert_nil afternoon.difference
    FAULTS.each { |name, fault| assert afternoon.difference(bundle: bundle_with(*fault)), "not noticed: #{name}" }
    assert_includes afternoon.difference(bundle: bundle_with(*FAULTS["a program that fails"])), "the engine failed"
    broken = bundle_with("engine", "module Offline", "modul Offline")
    assert_raises(Offline::Laptop::Crashed) { afternoon.difference(bundle: broken) }
  end

  test "it notices the free players of a cut forgotten" do
    fault = bundle_with("engine", "(cut.flat_map(&:seatings) + advanced)", "cut.flat_map(&:seatings)")
    assert cut_with_byes(10, 12).difference(bundle: fault)
  end

  # What a developer does by mistake: a question to the database changes on the site only. It takes a few tournaments
  # before this one moves a player.
  test "it notices a site that goes another way" do
    question = EventParticipant.method(:small_pod_counts_for)
    EventParticipant.define_singleton_method(:small_pod_counts_for) { |*, **| {} }
    noticed =
      (2504..2520).find do |seed|
        Offline::Afternoon.new(seed, organizer: @organizer, players: 11, uneven_field: "pods_of_three",
                                     swiss_rounds_count: 5, top_cut_size: 0, rates: { copy: 0 }).play!.difference
      end
    assert noticed
  ensure
    EventParticipant.define_singleton_method(:small_pod_counts_for, question)
  end

  private

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  def assert_same(afternoon, play: true)
    afternoon.play! if play
    difference = afternoon.difference
    assert difference.nil?, "the laptop would pair differently; update offline/engine.rb\n\n#{difference}"
  end

  def bundle_with(file, from, to)
    bundle = JSON.parse(NoInternet::Bundle.text)
    text = file == "engine" ? bundle["engine"] : bundle["files"].fetch(file)
    assert_includes text, from, "this test's fault no longer exists in #{file}"
    text.gsub!(from, to)
    JSON.generate(bundle)
  end

  # One swiss round, then the cut; the block does something in between.
  def play_to_the_cut(afternoon)
    afternoon.start!
    play_round(afternoon)
    yield if block_given?
    afternoon.cut!
    afternoon.copy!
  end

  def cut_with_byes(cut, players)
    afternoon = Offline::Afternoon.new(2100 + cut, organizer: @organizer, players: players, swiss_rounds_count: 1,
                                                   top_cut_size: cut, rates: { drop: 0 })
    play_to_the_cut(afternoon)
    2.times { drop_the_first_bye(afternoon) }
    afternoon.undo_drop!(afternoon.dropped.first)
    afternoon.undo_round!
    afternoon.close!
    drop_the_first_bye(afternoon) if afternoon.cut!
    play_round(afternoon)
    afternoon
  end

  def play_round(afternoon)
    afternoon.publish!
    afternoon.results!
    afternoon.close!
  end

  def drop_the_first_bye(afternoon)
    free = afternoon.latest.byes.pluck(:event_participant_id) & afternoon.playing
    afternoon.drop!(free.min) if free.any?
  end
end
