# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

class NoInternetHoldTest < ActiveSupport::TestCase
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

  test "never released by time" do
    Hold.take(@event, by: @by, laptop: @laptop)
    travel(3.days) { [Results::ExpirePendingJob, NoInternet::TrimJob, Admin::TrimJob].each(&:perform_now) }

    assert_predicate @event.reload, :no_internet_held?
  end
end
