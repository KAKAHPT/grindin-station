# frozen_string_literal: true

require "test_helper"

module SavedEvents
  # Owner, 2026-12-09: saving an event tells the player when few places are left and when a date to be announced is
  # set; once each, never to someone already in the event. No notice when registration opens (owner's choice).
  class NotifyTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    setup do
      @event = Tournament.create!(name: "Saved Cup", event_organizer: event_organizers(:standard_organizer),
                                  start_time: 1.week.from_now, end_time: 2.weeks.from_now, maximum_participants: 8)
      @alice = users(:player_one)
      @bob = users(:player_two)
    end

    def save!(user, event = @event) = SavedEvent.create!(user: user, event: event)

    def kinds(kind) = Notification.where(kind: kind, subject: @event)

    def enroll(user, **attributes)
      @event.event_participants.create!(player: user.player, accepted_terms: true, **attributes)
    end

    # Enrolls the next `count` players of the pool (player_three onwards), never one already in.
    def fill(count)
      @pool ||= players(:player_three, :player_four, :player_five, :player_six, :player_seven, :player_eight)
      @pool.shift(count).each { |player| @event.event_participants.create!(player: player, accepted_terms: true) }
    end

    test "registered savers are skipped, dropped ones are not" do
      @event.update!(date_tba: true)
      save!(@alice)
      save!(@bob)
      enroll(@alice)
      enroll(@bob, dropped: true)
      @event.update!(date_tba: false)
      assert_equal [@bob.id], kinds("saved_date_announced").pluck(:user_id)
    end

    test "a guest in the event does not silence it for the others" do
      @event.update!(date_tba: true)
      save!(@bob)
      @event.event_participants.create!(player: Player.create!(key: "guest-y", guest_name: "Guest"),
                                        accepted_terms: true)
      @event.update!(date_tba: false)
      assert_equal [@bob.id], kinds("saved_date_announced").pluck(:user_id)
    end

    test "registration opening sends nothing (owner: no such notice)" do
      @event.update_column(:state, Tournament.states.fetch("draft")) # rubocop:disable Rails/SkipsModelValidations
      save!(@alice)
      @event.update!(state: "registration_open")
      assert_empty Notification.where(user: @alice)
    end

    test "date announced only when TBA is lifted" do
      @event.update!(date_tba: true)
      save!(@alice)
      @event.update!(name: "Renamed")
      assert_empty kinds("saved_date_announced")

      @event.update!(date_tba: false)
      assert_equal [@alice.id], kinds("saved_date_announced").pluck(:user_id)
    end

    test "few places when 5 or fewer are left, once" do
      save!(@alice)
      perform_enqueued_jobs do
        fill(2)
        assert_empty kinds("saved_few_seats")
        fill(3)
      end
      assert_equal [@alice.id], kinds("saved_few_seats").pluck(:user_id)

      perform_enqueued_jobs { enroll(@bob) }
      assert_equal 1, kinds("saved_few_seats").count
    end

    test "a promotion from the waiting list can trigger the few places notice" do
      save!(@alice)
      fill(2)
      waiting = enroll(@bob, waitlisted: true, waitlist_position: 1)
      assert_empty kinds("saved_few_seats")

      perform_enqueued_jobs { waiting.update!(waitlisted: false, waitlist_position: nil) }
      assert_equal [@alice.id], kinds("saved_few_seats").pluck(:user_id)
    end

    test "no limit, no few places notice" do
      @event.update!(maximum_participants: nil)
      save!(@alice)
      perform_enqueued_jobs { fill(6) }
      assert_empty kinds("saved_few_seats")
    end

    test "leagues get no date notice" do
      league = LeagueBuilder.build(players: 0, organizer: event_organizers(:standard_organizer))
      save!(@alice, league)
      league.update!(start_time: league.start_time + 1.day)
      assert_empty Notification.where(kind: "saved_date_announced")
    end
  end
end
