# frozen_string_literal: true

require "test_helper"

module Road
  # The notice when a qualifier ends (owner, 2026-12-16): 7 days to pick, one bell notice to its organizers.
  class DueTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
      @event.update!(road_ticket_count: 2)
      @staff_organizer = staff("organizer")
      @judge = staff("judge")
    end

    teardown { Features.settings = nil }

    test "a finished qualifier with empty tickets gets 7 days and one notice per organizer" do
      travel_to Time.zone.local(2026, 12, 16, 18, 0) do
        assert Due.start(@event)
        assert_equal Time.zone.local(2026, 12, 23, 18, 0), @event.reload.road_due_at
        assert_equal Time.current, @event.road_notified_at
      end
      told = Notification.where(kind: "road_tickets_due", subject: @event).pluck(:user_id)
      assert_equal [users(:organizer_user).id, @staff_organizer.id].sort, told.sort
      assert_not_includes told, @judge.id
    end

    test "a second start sends nothing and keeps the deadline" do
      Due.start(@event)
      due = @event.reload.road_due_at
      assert_no_difference("Notification.count") { assert_not Due.start(@event) }
      assert_equal due, @event.reload.road_due_at
    end

    # Final review, 2026-12-16: the by-hand notice said "no automatic pick"; the deadline's notice says there is one.
    test "told by hand before: the deadline still sends its own notice" do
      @event.update_columns(road_notified_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
      assert_difference("Notification.where(kind: 'road_tickets_due').count", 2) { assert Due.start(@event) }
      assert @event.reload.road_due_at
    end

    test "finishing a qualifier keeps the saved change on the caller's record (the Settings audit reads it)" do
      @event.update_columns(state: "swiss") # rubocop:disable Rails/SkipsModelValidations
      event = Tournament.find(@event.id)
      event.update!(state: "finished")
      assert @event.reload.road_due_at, "the finish started the deadline"
      assert_equal %w[swiss finished], event.state_previous_change
    end

    test "nothing for every ticket given, a non-qualifier, one taken off, one not finished, or the module off" do
      entries = @event.event_participants.to_a
      @event.road_tickets.create!(event_participant: entries[0], number: 1)
      @event.road_tickets.create!(event_participant: entries[1], number: 2)
      assert_not Due.start(@event)

      other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
      assert_not Due.start(other)

      off = qualifier { |event| event.update_column(:road_excluded, true) } # rubocop:disable Rails/SkipsModelValidations
      assert_not Due.start(off)
      assert_not Due.start(qualifier(state: :swiss))
      assert_not Due.start(qualifier(state: :canceled))

      Features.settings = Features.launch
      assert_not Due.start(qualifier)
      assert_equal 0, Notification.where(kind: "road_tickets_due").count
    end

    test "days left: whole days rounded up, never under 1" do
      travel_to Time.zone.local(2026, 12, 16, 18, 0) do
        @event.road_due_at = Time.zone.local(2026, 12, 23, 18, 0)
        assert_equal 7, Due.days_left(@event)
        @event.road_due_at = Time.zone.local(2026, 12, 17, 9, 0)
        assert_equal 1, Due.days_left(@event)
        @event.road_due_at = 2.hours.ago
        assert_equal 1, Due.days_left(@event)
      end
    end

    private

    def staff(role)
      user = User.create!(name: "Road #{role}", email_address: "road-#{role}@example.com", password: "password123")
      @event.event_staff.create!(user: user, role: role)
      user
    end

    def qualifier(state: :finished)
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: state)
      event.update_column(:road_ticket_count, 2) # rubocop:disable Rails/SkipsModelValidations
      yield event if block_given?
      event.reload
    end
  end
end
