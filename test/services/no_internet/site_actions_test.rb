# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# What a log may ask of the site, and what the tournament does not allow. Whole tournaments are in way_back_test.rb.
class NoInternetSiteActionsTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include NoInternetEvent

  setup do
    @event = running_event(rounds: 2, cut: 0)
    @by = users(:organizer_user)
    @actions = NoInternet::SiteActions.new(@event.id, by: @by)
    @round = @event.rounds.first
  end

  test "the round that would end the tournament is left for the site" do
    results
    act("close", round: 1)
    act("publish", round: 2)
    results(2)

    assert_equal "would_finish", refused("close", round: 2)
    assert_not_predicate @event.reload, :finished?
  end

  test "a table a phone had contested, or called a judge to, does not hold a round closed in the room" do
    results
    contested, called = @round.pods.order(:number).to_a
    contested.update!(disputed: true)
    call = JudgeCalls::Open.call(event: @event, pod: called, reason: "Judge!")
    act("close", round: 1)

    assert_predicate @round.reload, :past?
    assert_equal [{ "round" => 1, "table" => 1 }, { "round" => 1, "table" => 2 }], @actions.overruled
    assert_equal ["closed", @by], [call.reload.status, call.acknowledged_by]
    assert_not_predicate contested.reload, :disputed?
  end

  test "what Organizer mode would not do is refused" do
    assert_equal "not_the_open_round", refused("publish", round: 2)
    assert_equal "published", refused("publish", round: 1)
    assert_equal "clock", refused("clock", round: 1)
    assert_equal "open_tables", refused("close", round: 1)
    assert_equal "first_round", refused("undo_round", round: 1)
    assert_equal "cut", refused("cut")
    results
    act("close", round: 1)

    assert_equal "not_published", refused("close", round: 2)
    assert_equal "not_published", refused("result", round: 2, table: 1, type: "Draw")
    assert_equal "not_the_open_round", refused("undo_round", round: 1)
  end

  test "a drop keeps its hour and its reason" do
    player = @event.event_participants.first
    left = 2.hours.ago.floor
    act("drop", at: left, player: player.id, reason: "no_show")
    player.reload

    assert_equal [true, "no_show", left], [player.dropped, player.drop_reason, player.dropped_at]
    act("undo_drop", player: player.id)
    player.reload

    assert_equal [false, nil], [player.dropped, player.dropped_at]
    player.update_columns(dropped: true, left_waitlist: true) # rubocop:disable Rails/SkipsModelValidations

    assert_equal "waiting_list", refused("undo_drop", player: player.id)
  end

  # The computer does not know of a report waiting on the site: closing the table here would make the two differ.
  test "a drop brought from the computer leaves a waiting report as it is, for the table's own result" do
    @event.update_columns(result_confirmation: "all") # rubocop:disable Rails/SkipsModelValidations
    pod = @round.pods.order(:number).first
    *others, last = pod.event_participants.to_a
    pod.update!(pending_result: { "type" => "Draw" }, confirmations: others.to_h { |p| [p.id, Time.current.iso8601] })

    NoInternet::Quiet.keep { act("drop", player: last.id, reason: "drop") }

    assert_predicate last.reload, :dropped?
    assert_empty pod.reload.results
    assert_equal({ "type" => "Draw" }, pod.pending_result)
  end

  test "in silence: nobody is told, and the rankings can still be asked for right after" do
    cache = ActiveSupport::Cache::MemoryStore.new
    was = Rails.cache
    Rails.cache = cache
    NoInternet::Quiet.keep do
      Rankings::RebuildJob.schedule!
      assert_not Live::BroadcastRoundJob.perform_later(@round)
    end

    assert_not cache.exist?(Rankings::RebuildJob::PENDING_KEY)
    assert_enqueued_with(job: Rankings::RebuildJob) { Rankings::RebuildJob.schedule! }
  ensure
    Rails.cache = was
  end

  private

  def act(name, at: Time.current, **fields)
    @actions.call({ "do" => name, **fields.stringify_keys }, at)
  end

  def refused(name, **) = assert_raises(NoInternet::SiteActions::Refused) { act(name, **) }.message

  def results(number = 1)
    tables = @event.rounds.find_by(number: number).pods
    tables.each { |pod| act("result", round: number, table: pod.number, type: "Draw") }
  end
end
