# frozen_string_literal: true

require "test_helper"

module Euro
  # Owner, 2026-12-11: who is above and who is below in the championship, as one tree: the Country Host TO, each
  # country with its country TO, and the regional TOs under them, with their events and tickets.
  class OrganizationTest < ActiveSupport::TestCase
    include EuroCircuit

    setup do
      @host = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @catalunya.update!(tickets: 12)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(400)
      { "ES" => 60, "PT" => 40, "DE" => 50 }.each { |country, tickets| euro_pool(country, tickets) }
      euro_accepted(@spain, tickets: 6)
      euro_accepted(@catalunya, tickets: 10)
    end

    def figures(row) = [row.events, row.used, row.total]

    test "the whole tree: hosts, then every country with tickets or a TO, by name" do
      tree = Organization.new

      assert_equal [@host], tree.hosts.map(&:role)
      assert_equal %w[DE PT ES], tree.countries.map(&:code)
      assert_equal [nil, @portugal, @spain], tree.countries.map(&:role)
      assert_equal([[], [], [@catalunya]], tree.countries.map { |country| country.regionals.map(&:role) })
    end

    test "each line counts the events and the tickets on events at it and under it" do
      tree = Organization.new
      spain = tree.countries.last

      assert_equal [2, 16, 60], figures(spain)
      assert_equal [1, 10, 12], figures(spain.regionals.first)
      assert_equal [0, 0, 50], figures(tree.countries.first)
      assert_equal [2, 16, 400], figures(tree.hosts.first)
    end

    test "the summary counts the people and the countries still without a TO" do
      tree = Organization.new

      assert_equal({ final_to: 1, country_to: 2, regional_to: 1 }, tree.people)
      assert_equal 4, tree.size
      assert_equal 1, tree.vacant
    end

    test "a country's own tree holds only that country" do
      tree = Organization.new(country: "ES")

      assert_equal %w[ES], tree.countries.map(&:code)
      assert_equal [@host], tree.hosts.map(&:role)
      assert_equal 2, tree.size
    end

    test "removed TOs and events out of the circuit are left out" do
      @catalunya.circuit_events.each { |entry| entry.update!(state: "withdrawn", tickets: 0) }
      @catalunya.update!(removed_at: Time.current)
      spain = Organization.new.countries.last

      assert_empty spain.regionals
      assert_equal [1, 6], [spain.events, spain.used]
    end
  end
end
