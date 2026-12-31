# frozen_string_literal: true

require "test_helper"

module Organizers
  class Community
    # The Players tab: search, filters, order and pages, none of which says more of a hidden profile than its row does.
    class ListTest < ActiveSupport::TestCase
      include CommunityWorld
      include Collaborators

      setup do
        travel_to Time.zone.local(2026, 12, 31, 12)
        @organizer = other_organizer
        @ines = community_player("Inês Valadas", country: "PT", elo: 1587)
        @marek = community_player("Marek Nowicki", country: "PL", elo: 1702)
        @bruno = community_player("Bruno Salgueiro", country: "PT")
        @hidden = community_player("Zoltan Private", country: "PL", elo: 1999, visibility: "private")
        played([@marek, @ines, @hidden], on: "2026-12-28")
        played([@ines, @bruno], on: "2026-11-02")
        played([@bruno], on: "2026-01-11")
        played([@bruno], on: "2026-01-12")
      end

      def list(**params) = List.new(Community.new(@organizer), params)
      def names(**) = list(**).rows.map { |row| row.name.split.first }

      test "opens on the most tournaments; level ones by the last one, then by name" do
        assert_equal %w[Bruno Inês Marek Zoltan], names
        assert_equal %w[tournaments desc], [list.sort, list.dir]
      end

      test "the search reads the name only, without accents or capitals" do
        assert_equal ["Inês"], names(q: " ines ")
        assert_equal ["Marek"], names(q: "NOWI")
        assert_empty names(q: @ines.user.handle)
        assert_empty names(q: @ines.user.email_address)
        assert_equal 4, names(q: " ").size
      end

      test "the country filter never finds a hidden profile, nor counts it" do
        assert_equal ["Marek"], names(country: "pl")
        assert_equal [["PT", 2], ["PL", 1]], list.countries
        assert_equal 4, names(country: "RO").size, "a country nobody is from is no filter"
      end

      test "regularity and last seen" do
        assert_equal ["Bruno"], names(regularity: "returning", seen: "3m") - ["Inês"]
        assert_equal %w[Marek Zoltan], names(regularity: "first")
        assert_equal %w[Inês Marek Zoltan], names(seen: "30d")
        assert_equal 4, names(seen: "1y").size
        assert_equal [nil, nil], list(regularity: "x", seen: "y").filters.values_at(:regularity, :seen)
      end

      test "each column orders both ways; whoever has nothing there comes last, a hidden profile among them" do
        assert_equal %w[Marek Inês Zoltan Bruno], names(sort: "elo")
        assert_equal %w[Inês Marek Zoltan Bruno], names(sort: "elo", dir: "asc")
        assert_equal "Zoltan", names(sort: "country").last
        assert_equal "Zoltan", names(sort: "country", dir: "desc").last
        assert_equal %w[Bruno Inês Marek Zoltan], names(sort: "player")
        assert_equal %w[Zoltan Marek Inês Bruno], names(sort: "player", dir: "desc")
        assert_equal %w[Inês Marek Zoltan Bruno], names(sort: "last")
        assert_equal "Zoltan", names(sort: "best").last
        assert_equal %w[Inês Bruno Marek Zoltan], names(sort: "regularity", dir: "desc")
        assert_equal(%w[tournaments desc], list(sort: "email", dir: "up").then { |row| [row.sort, row.dir] })
      end

      test "tickets held order the Euro column" do
        event = played([@marek, @hidden], on: "2026-12-29", road_ticket_count: 1)
        event.road_tickets.create!(number: 1, event_participant: event.event_participants.find_by(player: @hidden))

        assert_equal "Zoltan", names(sort: "euro").first
        assert_equal 1, Community.new(@organizer).tickets(@hidden.id)
        assert_equal 0, Community.new(@organizer).tickets(@marek.id)
      end

      test "twenty-five a page, a page past the end is the last, and every match can be chosen up to the limit" do
        played(Array.new(26) { |i| community_player(format("Extra %02d", i)) }, on: "2026-12-30")

        assert_equal 25, list.page.size
        assert_equal 5, list(page: "2").page.size
        assert_equal 5, list(page: "99").page.size
        assert_equal 25, list(page: "-1").page.size
        assert_equal 30, list(page: "2").page.total_count
        assert_equal 26, list(q: "extra").ids.size
        assert_equal ::Community::MOST, 500
      end
    end
  end
end
