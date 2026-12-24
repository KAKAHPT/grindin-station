# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

class NoInternetHoldTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper
  include NoInternetEvent

  Hold = NoInternet::Hold

  setup do
    @event = running_event
    @by = users(:organizer_user)
    @laptop = SecureRandom.uuid
  end

  teardown { Features.settings = nil }

  test "a computer takes the event, says so once and keeps it alive when it asks again" do
    hold = assert_enqueued_with(job: Live::BroadcastRoundJob) { Hold.take(@event, by: @by, laptop: @laptop) }.then { Hold.sole }

    assert_equal [1, @laptop, @by], [hold.number, hold.laptop, hold.user]
    assert_predicate @event.reload, :no_internet_held?
    assert_equal ["emergency_hold_taken"], AuditEvent.where(event: @event).pluck(:action)

    travel 5.minutes do
      assert_no_enqueued_jobs { assert_equal hold, Hold.take(@event, by: @by, laptop: @laptop, number: 1) }
      assert_in_delta Time.current, hold.reload.last_seen_at, 1
    end
    assert_equal 1, Hold.count
  end

  test "one computer at a time; one set from a phone passes to the computer" do
    phone = Hold.take(@event, by: @by)

    assert_equal phone, Hold.take(@event, by: @by), "pressed twice"
    assert_equal phone, Hold.take(@event, by: @by, laptop: @laptop)
    assert_equal @laptop, phone.reload.laptop
    assert_raises(Hold::Taken) { Hold.take(@event, by: @by, laptop: SecureRandom.uuid) }
    assert_equal phone, Hold.take(@event, by: @by), "a phone asks about an event already held"
  end

  test "taken back: the number goes up, and the computer that had it does not take it again by itself" do
    Hold.take(@event, by: @by, laptop: @laptop)
    Hold.take_back(@event, by: @by)

    assert_not_predicate @event.reload, :no_internet_held?
    assert_equal %w[emergency_hold_taken emergency_hold_taken_back],
                 AuditEvent.where(event: @event).order(:created_at).pluck(:action)
    assert_raises(Hold::TakenBack) { Hold.take(@event, by: @by, laptop: @laptop, number: 1) }
    assert_equal 2, Hold.take(@event, by: @by, laptop: @laptop).number, "a person pressed the button again"
    assert_nothing_raised { 2.times { Hold.take_back(@event, by: @by) } }
  end

  test "taken back and then held from a phone: the old computer, with its old number, does not get it" do
    Hold.take(@event, by: @by, laptop: @laptop)
    Hold.take_back(@event, by: @by)
    phone = Hold.take(@event, by: @by)

    assert_raises(Hold::TakenBack) { Hold.take(@event, by: @by, laptop: @laptop, number: 1) }
    assert_nil phone.reload.laptop
    other = SecureRandom.uuid

    assert_equal phone, Hold.take(@event, by: @by, laptop: other)
    assert_equal phone, Hold.take(@event, by: @by, laptop: other, number: 2)
  end

  test "given back by the computer that did nothing with it, and by no other" do
    Hold.take(@event, by: @by, laptop: @laptop)
    [[SecureRandom.uuid, 1, @by], [@laptop, 2, @by], [nil, 1, @by],
     [@laptop, 1, staff_member(@event, "judge")]].each do |laptop, number, by|
      assert_nil Hold.leave(@event, laptop: laptop, number: number, by: by)
    end
    assert_predicate @event.reload, :no_internet_held?
    hold = assert_enqueued_with(job: Live::BroadcastRoundJob) { Hold.leave(@event, laptop: @laptop, number: 1, by: @by) }.then { Hold.sole }

    assert_equal ["left", @by], [hold.release_reason, hold.released_by]
    assert_not_predicate @event.reload, :no_internet_held?
    assert_equal 2, Hold.take(@event, by: @by, laptop: @laptop, number: 1, since: 1.hour.ago).number, "started again"
  end

  test "a computer switched on again late does not take a tournament that came back without it" do
    copied = Time.current
    other = SecureRandom.uuid
    %w[updated kept_site].each_with_index do |reason, index|
      Hold.take(@event, by: @by, laptop: other)
      @event.with_lock { Hold.release(@event, reason: reason) }

      assert_raises(Hold::GoneOn) { Hold.take(@event, by: @by, laptop: @laptop, since: copied) }
      next if index.zero?

      assert_raises(Hold::GoneOn) { Hold.take(@event, by: @by, laptop: @laptop, number: index, since: copied) }
      assert_not_predicate @event.reload, :no_internet_held?
    end
    phone = Hold.take(@event, by: @by)

    assert_raises(Hold::GoneOn) { Hold.take(@event, by: @by, laptop: @laptop, since: copied) }
    assert_nil phone.reload.laptop, "set from a phone for the computer that has the event now"
    assert_equal phone, Hold.take(@event, by: @by, laptop: @laptop, since: Time.current), "prepared again since"
  end

  test "a computer whose own update came in asks again only for what it did after" do
    Hold.take(@event, by: @by, laptop: @laptop)
    @event.with_lock { Hold.release(@event, reason: "updated") }

    assert_equal 2, Hold.take(@event, by: @by, laptop: @laptop, number: 1, since: 1.hour.ago).number
    @event.with_lock { Hold.release(@event, reason: "kept_site") }

    assert_raises(Hold::GoneOn) { Hold.take(@event, by: @by, laptop: @laptop, number: 2, since: 1.hour.ago) }
  end

  test "taken back from a dead computer: the spare one that goes on takes the event" do
    copied = Time.current
    Hold.take(@event, by: @by, laptop: SecureRandom.uuid)
    Hold.take_back(@event, by: @by)

    assert_equal 2, Hold.take(@event, by: @by, laptop: @laptop, since: copied).number
  end

  test "only a multiplayer tournament being played, and only while the module is on" do
    one_v_one = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                        format: "one_v_one")
    over = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    [one_v_one, over].each { |event| assert_raises(Hold::NotAllowed) { Hold.take(event, by: @by) } }

    hold = Hold.take(@event, by: @by, laptop: @laptop)
    Features.settings = Features.launch

    assert_equal hold, Hold.take(@event, by: @by, laptop: @laptop), "held already: it stays"
    Hold.take_back(@event, by: @by)
    assert_raises(Hold::NotAllowed) { Hold.take(@event, by: @by, laptop: @laptop) }
  end

  # Leagues and events nobody holds go on as ever: round_undo_test.rb and pressed_twice_at_once_test.rb.
  test "a round of a held event is neither closed nor undone, but by the update itself" do
    round = @event.rounds.first
    round.pods.each { |pod| Results::Apply.call(pod: pod, type: "Draw") }
    stale = Round.find(round.id)
    Hold.take(@event, by: @by, laptop: @laptop)

    [round, stale].each { |one| assert_raises(NoInternet::Held) { one.close! } }
    assert(NoInternet::Quiet.keep { round.close! })
    second = @event.rounds.find_by!(number: 2)
    assert_raises(NoInternet::Held) { second.undo! }
    assert(NoInternet::Quiet.keep { second.undo! })
    assert_equal [[1, nil]], @event.rounds.reload.pluck(:number, :finished_at)
  end

  test "never released by time" do
    Hold.take(@event, by: @by, laptop: @laptop)
    travel(3.days) { [Results::ExpirePendingJob, NoInternet::TrimJob, Admin::TrimJob].each(&:perform_now) }

    assert_predicate @event.reload, :no_internet_held?
  end
end
