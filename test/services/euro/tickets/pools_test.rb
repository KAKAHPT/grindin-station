# frozen_string_literal: true

require "test_helper"

module Euro
  module Tickets
    class PoolsTest < ActiveSupport::TestCase
      include EuroCircuit

      setup do
        @final = euro_final_to(users(:player_one))
        @spain = euro_country_to(users(:player_two), country: "ES")
        @catalunya = euro_regional_to(users(:player_three), parent: @spain)
        @portugal = euro_country_to(users(:player_four), country: "PT")
        euro_seats(100)
      end

      def refused(reason, number = nil, &block)
        error = assert_raises(Refused, &block)
        assert_equal reason, error.reason
        assert_equal number, error.number if number
      end

      test "the Final TO sets a country's pool, audited, never past the seats" do
        SetPool.call(by: euro_access(users(:player_one)), country: "ES", tickets: 60)

        assert_equal 60, Ledger.new.pool("ES")
        assert_equal({ "country" => "ES", "from" => 0, "to" => 60 },
                     AuditEvent.where(action: "euro_pool_set").last.data)
        refused(:over_seats, 40) { SetPool.call(by: euro_access(users(:player_one)), country: "PT", tickets: 41) }
        assert_equal 0, Ledger.new.pool("PT")
      end

      test "only the Final TO (or a site admin) sets pools" do
        refused(:not_allowed) { SetPool.call(by: euro_access(users(:player_two)), country: "ES", tickets: 5) }
        SetPool.call(by: euro_access(users(:admin_user)), country: "ES", tickets: 5)

        assert_equal 5, Ledger.new.pool("ES")
      end

      test "a pool is not lowered below what is committed under it" do
        euro_pool("ES", 30)
        @catalunya.update!(tickets: 10)
        euro_accepted(@spain, tickets: 8)

        refused(:below_committed, 18) do
          SetPool.call(by: euro_access(users(:player_one)), country: "ES", tickets: 17)
        end
        SetPool.call(by: euro_access(users(:player_one)), country: "ES", tickets: 18)
      end

      test "a country TO shares the pool with their own regional TOs, never past it" do
        euro_pool("ES", 30)
        euro_accepted(@spain, tickets: 8)

        SetShare.call(by: euro_access(users(:player_two)), role: @catalunya, tickets: 22)
        assert_equal 22, @catalunya.reload.tickets
        refused(:over_pool, 22) { SetShare.call(by: euro_access(users(:player_two)), role: @catalunya, tickets: 23) }
      end

      test "a share is not lowered below what the regional TO's events use, nor set by another country's TO" do
        euro_pool("ES", 30)
        @catalunya.update!(tickets: 10)
        euro_accepted(@catalunya, tickets: 6)

        refused(:below_used, 6) { SetShare.call(by: euro_access(users(:player_two)), role: @catalunya, tickets: 5) }
        refused(:not_allowed) { SetShare.call(by: euro_access(users(:player_four)), role: @catalunya, tickets: 8) }
        refused(:not_allowed) { SetShare.call(by: euro_access(users(:player_three)), role: @catalunya, tickets: 8) }
        SetShare.call(by: euro_access(users(:player_one)), role: @catalunya, tickets: 6)
        assert_equal 6, @catalunya.reload.tickets
      end

      test "negative or silly numbers are refused" do
        refused(:bad_number) { SetPool.call(by: euro_access(users(:player_one)), country: "ES", tickets: -1) }
        refused(:bad_number) { SetPool.call(by: euro_access(users(:player_one)), country: "ES", tickets: "abc") }
        refused(:bad_country) { SetPool.call(by: euro_access(users(:player_one)), country: "ZZZ", tickets: 1) }
      end
    end
  end
end
