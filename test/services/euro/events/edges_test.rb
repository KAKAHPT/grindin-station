# frozen_string_literal: true

require "test_helper"

module Euro
  module Events
    # What happens around the chain: people leaving, tournaments canceled, and who is told at each step.
    class EdgesTest < ActiveSupport::TestCase
      include EuroTickets

      REASON = "The date clashes with another event."

      setup do
        @final = euro_final_to(users(:player_one))
        @spain = euro_country_to(users(:player_two), country: "ES")
        @catalunya = euro_regional_to(users(:player_three), parent: @spain)
        euro_seats(100)
        euro_pool("ES", 30)
        @catalunya.update!(tickets: 10)
      end

      def submit(role, user, tickets: 4)
        Submit.call(by: euro_access(users(user)), event: euro_tournament(role), tickets: tickets)
      end

      def notices(user) = users(user).notifications.order(:created_at).pluck(:kind)

      test "each step tells exactly the next person, once" do
        entry = submit(@catalunya, :player_three)
        assert_equal ["euro_event_waiting"], notices(:player_two)
        assert_empty notices(:player_one)

        SendOn.call(by: euro_access(users(:player_two)), euro_event: entry)
        assert_equal ["euro_event_waiting"], notices(:player_one)
        SendBack.call(by: euro_access(users(:player_one)), euro_event: entry, note: REASON)
        assert_equal ["euro_event_sent_back"], notices(:player_three)
        Resubmit.call(by: euro_access(users(:player_three)), euro_event: entry)
        SendOn.call(by: euro_access(users(:player_two)), euro_event: entry)
        Accept.call(by: euro_access(users(:player_one)), euro_event: entry)

        assert_equal %w[euro_event_sent_back euro_event_accepted], notices(:player_three)
        assert_equal %w[euro_event_waiting euro_event_waiting], notices(:player_one)
        assert_equal %w[euro_event_waiting euro_event_waiting], notices(:player_two)
      end

      test "with no Final TO the site admins are told" do
        Roles::Remove.call(by: users(:admin_user), role: @final)
        submit(@spain, :player_two)

        assert_equal ["euro_event_waiting"], users(:admin_user).notifications.pluck(:kind)
      end

      test "a TO with an accepted event still to be played is not removed" do
        entry = euro_accepted(@catalunya, tickets: 4)

        assert_equal :has_events, Roles::Remove.call(by: users(:admin_user), role: @catalunya)
        assert_nil @catalunya.reload.removed_at

        entry.event.update_column(:state, ::Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
        assert_equal :has_tickets_to_give, Roles::Remove.call(by: users(:admin_user), role: @catalunya)

        Tickets::Close.call(by: euro_access(users(:player_three)), euro_event: entry)
        assert_equal true, Roles::Remove.call(by: users(:admin_user), role: @catalunya)
      end

      test "removing a TO withdraws their requests and returns the unused tickets to the country" do
        played = euro_finished(@catalunya, tickets: 4, players: 4)
        euro_give(played, :player_three, *euro_placed(played))
          .each { |ticket| Tickets::Approve.call(by: euro_access(users(:player_one)), ticket: ticket) }
        pending = submit(@catalunya, :player_three, tickets: 3)
        assert_equal 20, Ledger.new.pool_free("ES")

        Roles::Remove.call(by: users(:admin_user), role: @catalunya)

        assert_equal "withdrawn", pending.reload.state
        assert_equal "accepted", played.reload.state
        assert_equal 4, @catalunya.reload.tickets
        assert_equal 26, Ledger.new.pool_free("ES")
        assert_raises(Refused) { SendOn.call(by: euro_access(users(:player_two)), euro_event: pending) }
      end

      test "a removed TO can no longer act on their requests" do
        entry = submit(@catalunya, :player_three)
        Roles::Remove.call(by: users(:admin_user), role: @catalunya)

        error = assert_raises(Refused) { Withdraw.call(by: euro_access(users(:player_three)), euro_event: entry) }
        assert_equal :not_allowed, error.reason
        assert_raises(Refused) { submit(@catalunya, :player_three) }
      end

      test "a canceled tournament frees its tickets and its request cannot move" do
        accepted = euro_accepted(@spain, tickets: 8)
        waiting = submit(@spain, :player_two)
        assert_equal 12, Ledger.new.pool_free("ES")

        [accepted, waiting].each { |entry| entry.event.update_column(:state, ::Tournament.states[:canceled]) } # rubocop:disable Rails/SkipsModelValidations

        assert_equal 20, Ledger.new.pool_free("ES")
        assert_empty Event.in_circuit
        error = assert_raises(Refused) { Accept.call(by: euro_access(users(:player_one)), euro_event: waiting.reload) }
        assert_equal :tournament_gone, error.reason
        Withdraw.call(by: euro_access(users(:player_two)), euro_event: waiting)
        assert_equal "withdrawn", waiting.reload.state
      end

      test "deleting the tournament deletes its request and frees the tickets" do
        entry = euro_accepted(@spain, tickets: 8)
        entry.event.destroy!

        assert_not Event.exists?(entry.id)
        assert_equal 20, Ledger.new.pool_free("ES")
      end

      test "the tickets are changed on the way up and a wrong number changes nothing" do
        entry = submit(@catalunya, :player_three, tickets: 4)
        SendOn.call(by: euro_access(users(:player_two)), euro_event: entry, tickets: 2)
        assert_equal [4, 2], [entry.reload.tickets_asked, entry.tickets]

        ["0", "-3", "abc", "2.5", "10000"].each do |wrong|
          error =
            assert_raises(Refused, wrong) do
              Accept.call(by: euro_access(users(:player_one)), euro_event: entry, tickets: wrong)
            end
          assert_equal :bad_number, error.reason
        end
        assert_equal ["with_final", 2], [entry.reload.state, entry.tickets]
      end

      test "a site admin does what the Final TO does" do
        entry = submit(@spain, :player_two)
        Accept.call(by: euro_access(users(:admin_user)), euro_event: entry)

        assert_predicate entry.reload, :accepted?
        assert_equal users(:admin_user), entry.decided_by
      end
    end
  end
end
