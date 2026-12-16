# frozen_string_literal: true

require "test_helper"

module Road
  # Every hour: deadlines for qualifiers marked after the end, the by-hand notice, Grindin's pick (owner, 2026-12-16).
  class AutoGiveJobTest < ActiveJob::TestCase
    teardown { Features.settings = nil }

    test "before the deadline nothing; after it the pick runs once" do
      event = qualifier
      event.update_columns(road_due_at: 2.days.from_now) # rubocop:disable Rails/SkipsModelValidations
      AutoGiveJob.perform_now
      assert_empty event.reload.road_tickets

      travel 3.days do
        AutoGiveJob.perform_now
        AutoGiveJob.perform_now
      end
      assert_equal 1, event.reload.road_tickets.size
      assert_equal 1, Notification.where(kind: "road_tickets_auto_given", user: users(:organizer_user)).count
    end

    test "a finished qualifier marked after the end gets its deadline and the notice" do
      event = qualifier
      assert_nil event.road_due_at

      AutoGiveJob.perform_now

      assert event.reload.road_due_at
      assert Notification.exists?(kind: "road_tickets_due", subject: event, user: users(:organizer_user))
      assert_empty event.road_tickets, "the pick waits for the 7 days"
    end

    test "a past qualifier not finished on the site gets one by-hand notice, never twice" do
      event = qualifier(state: :registration_open)
      event.update_columns(start_time: 3.days.ago, end_time: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
      soon = qualifier(state: :registration_open) # its last day is tomorrow
      tba = qualifier(state: :registration_open)
      tba.update_columns(start_time: 3.days.ago, end_time: 2.days.ago, date_tba: true) # rubocop:disable Rails/SkipsModelValidations

      2.times { AutoGiveJob.perform_now }

      by_hand = Notification.where(kind: "road_tickets_by_hand", user: users(:organizer_user))
      assert_equal [event.id], by_hand.pluck(:subject_id)
      assert event.reload.road_notified_at
      assert_nil event.road_due_at
      assert_nil soon.reload.road_notified_at
      assert_nil tba.reload.road_notified_at
    end

    test "draft, canceled and taken-off qualifiers, and the module off, get nothing" do
      draft = qualifier(state: :draft)
      canceled = qualifier(state: :canceled)
      excluded = qualifier
      excluded.update_columns(road_excluded: true) # rubocop:disable Rails/SkipsModelValidations
      [draft, canceled].each { |e| e.update_columns(start_time: 3.days.ago, end_time: 2.days.ago) } # rubocop:disable Rails/SkipsModelValidations
      AutoGiveJob.perform_now

      Features.settings = Features.launch
      off = qualifier
      AutoGiveJob.perform_now

      [draft, canceled, excluded, off].each do |event|
        event.reload
        assert_nil event.road_due_at
        assert_nil event.road_notified_at
      end
      assert_equal 0, Notification.where("kind LIKE 'road_%'").count
    end

    test "reopened after the pick and finished again: no notice, no second pick" do
      event = qualifier
      event.update_columns(road_due_at: 1.minute.ago, road_notified_at: 8.days.ago) # rubocop:disable Rails/SkipsModelValidations
      AutoGiveJob.perform_now
      assert event.reload.road_auto_given_at
      event.road_tickets.destroy_all # the organizer emptied the ticket while it was reopened
      event.update_columns(state: "swiss") # rubocop:disable Rails/SkipsModelValidations
      event.update_columns(state: "finished") # rubocop:disable Rails/SkipsModelValidations

      assert_no_difference("Notification.count") do
        Tournaments::FinishTournamentJob.perform_now(event.reload)
        AutoGiveJob.perform_now
      end
      assert_empty event.reload.road_tickets
    end

    private

    def qualifier(state: :finished)
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: state)
      event.update_column(:road_ticket_count, 1) # rubocop:disable Rails/SkipsModelValidations
      event.event_participants.order(:created_at).each_with_index do |entry, i|
        entry.update_column(:final_position, i + 1) # rubocop:disable Rails/SkipsModelValidations
      end
      event.reload
    end
  end
end
