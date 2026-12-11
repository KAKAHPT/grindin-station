# frozen_string_literal: true

require "test_helper"

module Euro
  class LedgerTest < ActiveSupport::TestCase
    include EuroCircuit

    setup do
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      euro_seats(400)
      euro_pool("ES", 40)
      euro_pool("PT", 30)
      @catalunya.update!(tickets: 12)
    end

    def ledger = Ledger.new

    test "seats, pools and what is free" do
      assert_equal 400, ledger.seats
      assert_equal 70, ledger.pooled
      assert_equal 330, ledger.free
      assert_equal 40, ledger.pool("ES")
      assert_equal 0, ledger.pool("FR")
    end

    test "a country's pool is spent by its regional shares and the country TO's own accepted events" do
      euro_accepted(@spain, tickets: 8)
      euro_accepted(@catalunya, tickets: 5)

      assert_equal 20, ledger.committed("ES") # 12 shared + 8 of the country TO's own; the regional's 5 sit in its share
      assert_equal 20, ledger.pool_free("ES")
      assert_equal 5, ledger.used(@catalunya)
      assert_equal 7, ledger.room(@catalunya)
      assert_equal 20, ledger.room(@spain)
      assert ledger.room_for?(@catalunya, 7)
      assert_not ledger.room_for?(@catalunya, 8)
    end

    test "only accepted events spend tickets, and a canceled tournament gives its tickets back" do
      Event.create!(event: euro_tournament(@spain), role: @spain, country: "ES", tickets_asked: 9, tickets: 9,
                    state: "with_final", state_since: Time.current)
      canceled = euro_accepted(@spain, tickets: 6)
      canceled.event.update_column(:state, Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations

      assert_equal 12, ledger.committed("ES")
      assert_equal 0, ledger.event_tickets(canceled)
    end

    test "a removed regional TO keeps only what its events used" do
      euro_accepted(@catalunya, tickets: 5, state: :finished)
      Roles::Remove.finish(by: nil, role: @catalunya)

      assert_equal 5, @catalunya.reload.tickets
      assert_equal 5, ledger.committed("ES")
    end

    test "the seats cannot go below the pools, and a pool is one per country" do
      championship = Championship.current
      championship.seats = 69

      assert_not championship.valid?
      assert_includes championship.errors.details[:seats].pluck(:error), :below_pools
      assert_not CountryPool.new(country: "ES", tickets: 1).valid?
    end
  end
end
