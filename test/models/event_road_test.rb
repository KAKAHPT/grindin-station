# frozen_string_literal: true

require "test_helper"

# Road to the cEDH European Championship (owner, 2026-12-16): an organizer marks a cEDH tournament as a qualifier
# with a number of tickets.
class EventRoadTest < ActiveSupport::TestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :draft)
  end

  test "the ticket count is a whole number from 1 to 999, blank means not a qualifier" do
    [0, 1000, -3].each do |count|
      @event.road_ticket_count = count
      assert_not @event.valid?, "#{count} should be refused"
      assert @event.errors[:road_ticket_count].any?
    end
    [1, 999].each do |count|
      @event.road_ticket_count = count
      assert @event.valid?, "#{count} should be accepted"
    end
    @event.road_ticket_count = ""
    assert @event.valid?
    assert_nil @event.road_ticket_count
    assert_not @event.road_qualifier?
  end

  test "only a multiplayer tournament can be a qualifier" do
    one_v_one = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                        state: :draft, format: "one_v_one")
    one_v_one.road_ticket_count = 2
    assert_not one_v_one.valid?
    assert one_v_one.errors[:road_ticket_count].any?

    league = leagues(:standard_league)
    league.road_ticket_count = 2
    assert_not league.valid?
    assert league.errors[:road_ticket_count].any?

    @event.road_ticket_count = 2
    assert @event.valid?
    assert @event.road_qualifier?
  end

  test "the count cannot go under the tickets already given" do
    @event.update!(road_ticket_count: 3)
    entries = @event.event_participants.to_a
    @event.road_tickets.create!(event_participant: entries[0], number: 1)
    @event.road_tickets.create!(event_participant: entries[1], number: 2)

    @event.road_ticket_count = 1
    assert_not @event.valid?
    assert @event.errors.added?(:road_ticket_count, :below_given, count: 2)
    @event.road_ticket_count = 2
    assert @event.valid?
    @event.road_ticket_count = nil
    assert_not @event.valid?, "a qualifier with holders cannot stop being one"
  end

  test "no longer a qualifier: its deadline and Grindin's marks go, so marking it again starts afresh" do
    @event.update!(road_ticket_count: 2)
    @event.update_columns(road_due_at: 1.day.ago, road_notified_at: 8.days.ago, road_auto_given_at: 1.day.ago, # rubocop:disable Rails/SkipsModelValidations
                          road_passed_over_ids: [@event.event_participants.first.id])

    @event.update!(road_ticket_count: nil)

    @event.reload
    assert_nil @event.road_due_at
    assert_nil @event.road_notified_at
    assert_nil @event.road_auto_given_at
    assert_empty @event.road_passed_over_ids
  end

  test "tickets left never go under zero" do
    @event.update!(road_ticket_count: 2)
    assert_equal 2, @event.road_tickets_left
    @event.road_tickets.create!(event_participant: @event.event_participants.first, number: 1)
    assert_equal 1, @event.reload.road_tickets_left
    @event.road_ticket_count = nil
    assert_equal 0, @event.road_tickets_left
  end

  test "listed on the Road: a qualifier that is not a draft, not canceled and not taken off" do
    @event.update!(road_ticket_count: 2)
    assert_not @event.road_listed?, "a draft is not listed"
    @event.update_column(:state, Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations
    assert @event.reload.road_listed?
    @event.update_column(:road_excluded, true) # rubocop:disable Rails/SkipsModelValidations
    assert_not @event.reload.road_listed?
    @event.update_columns(road_excluded: false, state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
    assert_not @event.reload.road_listed?
  end

  test "the last day is the end date, else the start date, never a date to be announced" do
    @event.update_columns(start_time: Time.zone.local(2027, 3, 6, 10), end_time: Time.zone.local(2027, 3, 7, 20)) # rubocop:disable Rails/SkipsModelValidations
    assert_equal Date.new(2027, 3, 7), @event.road_last_day
    @event.end_time = nil
    assert_equal Date.new(2027, 3, 6), @event.road_last_day
    @event.date_tba = true
    assert_nil @event.road_last_day
  end

  test "deleting the tournament deletes its tickets" do
    @event.update!(road_ticket_count: 1)
    @event.road_tickets.create!(event_participant: @event.event_participants.first, number: 1)
    assert_difference("RoadTicket.count", -1) { @event.destroy }
  end

  test "seven days to pick" do
    assert_equal 7, Road::PICK_DAYS
  end
end
