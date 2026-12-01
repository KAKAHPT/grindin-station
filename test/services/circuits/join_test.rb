# frozen_string_literal: true

require "test_helper"

module Circuits
  # An event's circuit choice: its own organizer's circuit joins at once; another organizer's open circuit sends a
  # request the circuit's owner approves or declines; a closed one is refused.
  class JoinTest < ActiveSupport::TestCase
    setup do
      @event = events(:small_tournament) # standard_organizer's
      @asker = @event.event_organizer.user
      @mine = Circuit.create!(name: "Mine", event_organizer: @event.event_organizer)
      owner = User.create!(name: "Circuit Owner", email_address: "owner-cr@example.com", password: "password123")
      owner.initialize_organizer
      @owner = owner
      @open = Circuit.create!(name: "National", event_organizer: owner.event_organizer, accepts_requests: true)
      @closed = Circuit.create!(name: "Private", event_organizer: owner.event_organizer)
    end

    test "an own circuit joins at once" do
      result = Join.call(@event, @mine.id, by: @asker)

      assert_equal :joined, result
      assert_equal @mine, @event.reload.circuit
    end

    test "another organizer's open circuit sends a request and notifies its owner; the event stays out" do
      assert_difference -> { Notification.where(user: @owner, kind: "circuit_request_received").count } do
        assert_equal :requested, Join.call(@event, @open.id, by: @asker)
      end

      assert_nil @event.reload.circuit
      request = @event.circuit_requests.pending.sole
      assert_equal [@open, @asker], [request.circuit, request.requested_by]
    end

    test "a closed circuit of another organizer is refused" do
      assert_equal :refused, Join.call(@event, @closed.id, by: @asker)
      assert_nil @event.reload.circuit
      assert_empty @event.circuit_requests
    end

    test "asking again for the same circuit keeps one request; another choice cancels it" do
      Join.call(@event, @open.id, by: @asker)
      Join.call(@event, @open.id, by: @asker)
      assert_equal 1, @event.circuit_requests.pending.count

      Join.call(@event, "", by: @asker)
      assert_empty @event.circuit_requests.pending
      assert_equal "canceled", @event.circuit_requests.sole.status
    end

    test "approving puts the event in the circuit and tells its organizer; Event accepts it" do
      Join.call(@event, @open.id, by: @asker)
      request = @event.circuit_requests.pending.sole

      assert_difference -> { Notification.where(user: @asker, kind: "circuit_request_approved").count } do
        request.approve!(by: @owner)
      end

      assert_equal @open, @event.reload.circuit
      assert_equal ["approved", @owner], [request.reload.status, request.decided_by]
      assert @event.valid?
    end

    test "declining leaves the event out and tells its organizer" do
      Join.call(@event, @open.id, by: @asker)

      assert_difference -> { Notification.where(user: @asker, kind: "circuit_request_declined").count } do
        @event.circuit_requests.pending.sole.decline!(by: @owner)
      end

      assert_nil @event.reload.circuit
    end

    test "Event still refuses another organizer's circuit without an approved request" do
      @event.circuit = @open
      assert_not @event.valid?
      assert @event.errors.added?(:circuit, :other_organizer)
    end
  end
end
