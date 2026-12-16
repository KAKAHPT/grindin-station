# frozen_string_literal: true

require "test_helper"

module Road
  # Every hour: deadlines for qualifiers marked after the end, the by-hand notice, Grindin's pick (owner, 2026-12-16).
  class AutoGiveJobTest < ActiveJob::TestCase # rubocop:disable Metrics/ClassLength -- one job, all its steps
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

    # Final review, 2026-12-16: a top cut still running after midnight of the last day is not "over off the site".
    test "a qualifier still being played after its last day gets no by-hand notice; finishing it tells the deadline" do
      events =
        %i[swiss single_elimination].map do |state|
          event = qualifier(state: state)
          event.update_columns(start_time: 1.day.ago.change(hour: 10), end_time: 1.day.ago.change(hour: 22)) # rubocop:disable Rails/SkipsModelValidations
          event
        end

      AutoGiveJob.perform_now

      events.each do |event|
        assert_nil event.reload.road_notified_at
        assert_not Tickets.open?(event), "the holders wait for the end"
      end
      assert_not Notification.exists?(kind: "road_tickets_by_hand")
      assert_empty Due.for(users(:organizer_user)), "no by-hand card while it is still played"

      event = events.last
      event.update_columns(state: "finished") # rubocop:disable Rails/SkipsModelValidations
      Tournaments::FinishTournamentJob.perform_now(event.reload)
      assert Notification.exists?(kind: "road_tickets_due", subject: event, user: users(:organizer_user))
    end

    test "told by hand, then finished on the site: the deadline notice comes too" do
      event = qualifier(state: :registration_closed)
      event.update_columns(start_time: 3.days.ago, end_time: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
      AutoGiveJob.perform_now
      assert Notification.exists?(kind: "road_tickets_by_hand", subject: event)

      event.update_columns(state: "finished") # rubocop:disable Rails/SkipsModelValidations
      Tournaments::FinishTournamentJob.perform_now(event.reload)

      assert event.reload.road_due_at
      assert Notification.exists?(kind: "road_tickets_due", subject: event, user: users(:organizer_user))
    end

    test "qualifiers with every ticket held are not looked at again every hour" do
      picked = qualifier # picked in time, deadline gone by
      picked.update_columns(road_due_at: 1.day.ago, road_notified_at: 8.days.ago) # rubocop:disable Rails/SkipsModelValidations
      marked = qualifier # held before it ever got a deadline
      gone = qualifier(state: :registration_closed) # played elsewhere, filled in by hand
      gone.update_columns(start_time: 3.days.ago, end_time: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
      [picked, marked, gone].each do |event|
        event.road_tickets.create!(event_participant: event.event_participants.first, number: 1,
                                   given_by: users(:organizer_user))
      end

      looked = []
      look = ->(event) { looked << event.id }
      replacing(Due, :start, look) do
        replacing(Due, :tell_by_hand, look) do
          replacing(Tickets::AutoGive, :call, look) { AutoGiveJob.perform_now }
        end
      end
      assert_empty looked
    end

    test "one qualifier that fails does not stop the others, and the failure is reported" do
      broken = qualifier
      fine = qualifier
      [broken, fine].each { |event| event.update_columns(road_due_at: 1.minute.ago, road_notified_at: 8.days.ago) } # rubocop:disable Rails/SkipsModelValidations
      give = Tickets::AutoGive.method(:call)
      failing = ->(event) { event.id == broken.id ? raise(ArgumentError, "boom") : give.call(event) }

      replacing(Tickets::AutoGive, :call, failing) do
        assert_error_reported(ArgumentError) { AutoGiveJob.perform_now }
      end
      assert_equal 1, fine.reload.road_tickets.size
    end

    private

    # Swaps a class or module method for the block's run, then puts the original back.
    def replacing(target, name, with)
      own = target.singleton_class.method_defined?(name, false) && target.method(name)
      target.define_singleton_method(name, &with)
      yield
    ensure
      own ? target.define_singleton_method(name, own) : target.singleton_class.send(:remove_method, name)
    end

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
