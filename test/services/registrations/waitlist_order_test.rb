# frozen_string_literal: true

require "test_helper"

module Registrations
  # The waiting list keeps its order whatever changes around it (general review, 2026-12-22).
  class WaitlistOrderTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    setup do
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                       state: :registration_open)
      @event.update!(maximum_participants: 4, waitlist_enabled: true)
      @one, @two, @three = %i[player_one player_two player_three].map { |key| enroll(key) }
    end

    def enroll(key) = Enroll.call(event: @event, player: players(key))
    def drop(participant) = Drop.call(participant: participant, by: users(:organizer_user))

    # A place free with people waiting, as an event may hold from before the rule.
    def free_a_place!
      playing.first.update_columns(dropped: true) # rubocop:disable Rails/SkipsModelValidations
    end

    def playing = @event.event_participants.enrolled
    def line = @event.event_participants.waitlist.reload.map { |entry| [entry.id, entry.waitlist_position] }

    test "a higher limit lets the first in line in, in order, and tells them" do
      assert_difference -> { Notification.where(kind: "waitlist_promoted").count }, 2 do
        @event.update!(maximum_participants: 6)
      end

      assert_not @one.reload.waitlisted?
      assert_not @two.reload.waitlisted?
      assert_equal [[@three.id, 1]], line
      assert_equal 6, playing.count
    end

    test "no limit at all empties the waiting list into the event" do
      @event.update!(maximum_participants: nil)

      assert_empty line
      assert_equal 7, playing.count
    end

    test "a higher limit promotes nobody once the swiss started" do
      @event.update_column(:state, "swiss") # rubocop:disable Rails/SkipsModelValidations
      @event.reload.update!(maximum_participants: 8)

      assert_equal 3, line.size
    end

    test "a place free while others wait goes to the first in line, never to the newcomer" do
      free_a_place!
      newcomer = enroll(:player_four)

      assert_not @one.reload.waitlisted?
      assert newcomer.waitlisted?
      assert_equal [@two.id, @three.id, newcomer.id], line.map(&:first)
      assert_equal [1, 2, 3], line.map(&:last)
    end

    test "with places for everyone waiting and one more, the newcomer comes in too" do
      3.times { free_a_place! }
      drop(@three)

      assert_empty line
      assert_not enroll(:player_four).waitlisted?
      assert_equal 4, playing.count
    end

    test "a drop brings nobody in while the event holds more players than its limit" do
      @event.update!(maximum_participants: 3)

      drop(playing.first)
      assert_equal [@one.id, @two.id, @three.id], line.map(&:first)
      assert_equal 3, playing.count

      drop(playing.first)
      assert_not @one.reload.waitlisted?
      assert_equal 3, playing.count
      assert_equal [[@two.id, 1], [@three.id, 2]], line
    end

    test "the same player dropped twice at once frees one place" do
      player = playing.first
      stale = EventParticipant.find(player.id)

      drop(player)
      drop(stale)

      assert_equal [[@two.id, 1], [@three.id, 2]], line
      assert_equal 4, playing.count
    end

    test "undoing a removal from the waiting list gives the same place in it back" do
      drop(@two)
      assert_equal [[@one.id, 1], [@three.id, 2]], line

      UndoDrop.call(participant: @two.reload)

      assert_equal [[@one.id, 1], [@two.id, 2], [@three.id, 3]], line
      assert_equal 4, playing.count
    end

    test "undone in any order, everyone is ahead of who signed up after them" do
      [@one, @two, @three].permutation(2).each do |first, second|
        drop(first.reload)
        drop(second.reload)
        UndoDrop.call(participant: first.reload)
        UndoDrop.call(participant: second.reload)

        assert_equal [[@one.id, 1], [@two.id, 2], [@three.id, 3]], line
      end
    end

    test "the line moved since the removal: still ahead of who signed up later" do
      fourth = enroll(:player_four)
      drop(@three)
      2.times { drop(playing.first) }
      assert_equal [fourth.id], line.map(&:first)

      UndoDrop.call(participant: @three.reload)

      assert_equal [@three.id, fourth.id], line.map(&:first)
    end

    test "a place freed after the removal goes to the player put back in line" do
      [@two, @three, @one].each { |entry| drop(entry) }
      drop(playing.first)
      assert_equal 3, playing.count

      assert UndoDrop.call(participant: @one.reload).enrolled?
      assert_empty line
      assert_equal 4, playing.count
    end

    test "a player removed from the waiting list never enters a tournament under way by an undo" do
      @event.update_column(:state, "swiss") # rubocop:disable Rails/SkipsModelValidations
      drop(@one.reload)
      assert_equal [[@two.id, 1], [@three.id, 2]], line

      assert UndoDrop.call(participant: EventParticipant.find(@one.id)).waitlisted?
      assert_equal [@one.id, @two.id, @three.id], line.map(&:first)
      assert_equal 4, playing.count
    end

    test "undoing the drop of someone who was in the event puts them back in it" do
      player = playing.first
      drop(player)

      UndoDrop.call(participant: player.reload)

      assert player.reload.enrolled?
      assert_nil player.drop_reason
    end
  end
end
