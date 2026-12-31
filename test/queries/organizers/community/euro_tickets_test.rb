# frozen_string_literal: true

require "test_helper"

module Organizers
  class Community
    class EuroTicketsTest < ActiveSupport::TestCase
      include CommunityWorld
      include Collaborators

      setup do
        travel_to Time.zone.local(2026, 12, 31, 12)
        @organizer = other_organizer
        @me = @organizer.user
        @rita = community_player("Rita")
        @marek = community_player("Marek")
      end

      def tickets = Community.new(@organizer).euro_tickets

      def give(event, number, player, by: nil)
        holder = event.event_participants.find_by!(player: player)
        event.road_tickets.create!(number: number, event_participant: holder, given_by: by)
      end

      test "one line per ticket: those still to choose first, soonest deadline first, then the newest tournament" do
        old = played([@rita], on: "2026-10-01", road_ticket_count: 1)
        give(old, 1, @rita, by: @me)
        later = played([@rita, @marek], on: "2026-12-28", road_ticket_count: 2, road_due_at: 4.days.from_now)
        give(later, 1, @marek)
        sooner = played([@rita], on: "2026-12-26", road_ticket_count: 1, road_due_at: 30.hours.from_now)

        assert_equal([[sooner, 1], [later, 2], [later, 1], [old, 1]], tickets.rows.map do |row|
          [row.event, row.number]
        end)
        assert_equal [2, 4, nil, nil], tickets.rows.map(&:days_left)
        assert_equal [2, 2], [tickets.set, tickets.to_choose]
        assert_equal [nil, nil, "Marek", "Rita"], tickets.rows.map(&:name)
      end

      test "who chose: the viewer, somebody else by name, or Grindin" do
        event = played([@rita, @marek, elena = community_player("Elena")], road_ticket_count: 3)
        give(event, 1, @rita, by: @me)
        give(event, 2, @marek, by: users(:organizer_user))
        give(event, 3, elena)

        assert_equal([[:you, nil], [:person, "Tournament Organizer"], [:grindin, nil]],
                     tickets.rows.map { |row| [row.chosen_by, row.chooser] })
      end

      test "a tournament of theirs gone by without being finished here is chosen by hand, with no deadline" do
        played([@rita], on: "2026-12-10", state: "registration_closed", road_ticket_count: 1)

        assert_equal([[false, nil]], tickets.rows.map { |row| [row.given?, row.days_left] })
      end

      test "the days are over once Grindin gave what it could" do
        played([@rita], road_ticket_count: 1, road_due_at: 1.day.ago, road_auto_given_at: 1.day.ago)

        assert_equal [nil], tickets.rows.map(&:days_left)
      end

      test "a qualifier still to play, taken off or without tickets has no line, nor a tab" do
        played([@rita], on: "2027-02-01", state: "registration_open", road_ticket_count: 2)
        played([@rita], road_ticket_count: 2, road_excluded: true)
        played([@rita])

        assert_empty tickets.rows
        assert_not tickets.any?
      end

      test "nothing of it while the Road is off" do
        played([@rita], road_ticket_count: 1)
        assert_predicate tickets, :any?

        Features.switch!(:road, false)
        assert_not tickets.any?
        assert_equal 0, Community.new(@organizer).tickets(@rita.id)
      end

      test "only who may open the holders card can choose" do
        own = played([@rita], road_ticket_count: 1)
        host = event_organizers(:standard_organizer)
        with, judging, together =
          Array.new(3) do
            played([@rita], organizer: host, road_ticket_count: 1).tap do |event|
              EventCollaboration.create!(event: event, event_organizer: @organizer, state: "accepted")
            end
          end
        EventStaff.create!(event: with, user: @me, role: "organizer")
        EventStaff.create!(event: judging, user: @me, role: "judge")

        can = tickets.rows.to_h { |row| [row.event.id, row.can_choose] }
        assert_equal({ own.id => true, with.id => true, judging.id => false, together.id => false }, can)
      end

      test "a holder's profile is hidden or not by the site's rule" do
        hidden = community_player("Hidden", visibility: "private")
        event = played([@rita, hidden, "By hand"], road_ticket_count: 3)
        give(event, 1, @rita)
        give(event, 2, hidden)
        event.road_tickets.create!(number: 3, event_participant: event.event_participants.find_by(final_position: 3))

        assert_equal([["Rita", @rita.user], ["Hidden", nil], ["By hand", nil]],
                     tickets.rows.map { |row| [row.name, row.person] })
      end
    end
  end
end
