# frozen_string_literal: true

require "test_helper"

# One ticket of a Road to Euro qualifier and its holder.
class RoadTicketTest < ActiveSupport::TestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    @event.update!(road_ticket_count: 2)
    @first, @second, @third = @event.event_participants.to_a
  end

  test "a number holds one player and a player holds one ticket of the event" do
    @event.road_tickets.create!(event_participant: @first, number: 1)
    assert_not RoadTicket.new(event: @event, event_participant: @second, number: 1).valid?
    assert_not RoadTicket.new(event: @event, event_participant: @first, number: 2).valid?
    assert RoadTicket.new(event: @event, event_participant: @second, number: 2).valid?
  end

  test "the number is within the event's tickets" do
    assert_not RoadTicket.new(event: @event, event_participant: @third, number: 0).valid?
    assert_not RoadTicket.new(event: @event, event_participant: @third, number: 3).valid?
  end

  test "the holder plays in this event" do
    other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    ticket = RoadTicket.new(event: @event, event_participant: other.event_participants.first, number: 1)
    assert_not ticket.valid?
    assert ticket.errors.added?(:event_participant, :not_in_event)
  end

  test "given by Grindin when nobody gave it" do
    assert RoadTicket.new(given_by: nil).given_by_grindin?
    assert_not RoadTicket.new(given_by: users(:organizer_user)).given_by_grindin?
  end
end
