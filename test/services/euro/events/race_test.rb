# frozen_string_literal: true

require "test_helper"

module Euro
  module Events
    # Two events are accepted at the same moment and only one fits the tickets left: one is accepted, the other
    # is refused. Real threads on real connections, so no wrapping transaction; the test removes what it made.
    class RaceTest < ActiveSupport::TestCase
      include EuroCircuit

      self.use_transactional_tests = false

      setup do
        @started = Time.current
        @organizers = EventOrganizer.pluck(:id)
        euro_final_to(users(:player_one))
        @spain = euro_country_to(users(:player_two), country: "ES")
        euro_seats(100)
        euro_pool("ES", 10)
        @entries =
          Array.new(2) do
            Event.create!(event: euro_tournament(@spain, players: 0), role: @spain, country: "ES", tickets_asked: 6,
                          tickets: 6, state: "with_final", state_since: Time.current)
          end
      end

      teardown do
        tournaments = ::Tournament.where(id: @entries.map(&:event_id))
        [Message, Event, CountryPool].each(&:delete_all)
        tournaments.find_each(&:destroy!)
        Role.delete_all
        Championship.delete_all
        EventOrganizer.where.not(id: @organizers).find_each(&:destroy!)
        [Notification, AuditEvent].each { |model| model.where(created_at: @started..).delete_all }
      end

      test "two acceptances at once never spend more than the country has" do
        gate = Concurrent::CountDownLatch.new(1)
        threads =
          @entries.map do |entry|
            Thread.new do
              ActiveRecord::Base.connection_pool.with_connection do
                gate.wait
                Accept.call(by: Access.new(User.find(users(:player_one).id)), euro_event: Event.find(entry.id))
                :accepted
              rescue Refused => e
                e.reason
              end
            end
          end
        gate.count_down
        outcomes = threads.map(&:value)

        assert_equal %i[accepted no_room], outcomes.sort, outcomes.inspect
        assert_equal 6, Ledger.new.committed("ES")
        assert_equal 1, Event.accepted.count
      end
    end
  end
end
