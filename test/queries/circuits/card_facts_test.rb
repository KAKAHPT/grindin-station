# frozen_string_literal: true

require "test_helper"

# What a circuit card shows besides its counts (owner's option B, 2026-12-17): the state from the period, the leader
# of the standings, the next event and the Road to Euro tickets of its qualifiers, for a whole list at once.
module Circuits
  class CardFactsTest < ActiveSupport::TestCase
    setup do
      @organizer = event_organizers(:standard_organizer)
      @circuit = circuits(:standard_circuit)
      @today = Time.zone.today
    end

    test "the state comes from the events' dates: upcoming, running, over; none without dates" do
      assert_nil facts.state

      stage(start_time: 3.days.from_now)
      assert_equal "upcoming", facts.state

      stage(start_time: 3.days.ago, state: :finished)
      assert_equal "running", facts.state

      @circuit.events.where("start_time > ?", Time.current).destroy_all
      assert_equal "over", facts.state
    end

    test "the organizer's own dates win over the events'" do
      stage(start_time: 3.days.ago, state: :finished)
      @circuit.update!(starts_on: @today + 10, ends_on: @today + 90)

      assert_equal "upcoming", facts.state
    end

    test "the leader is the first of the standings, with points; nobody without standings or points" do
      assert_nil facts.leader

      @circuit.circuit_standings.create!(player: players(:player_one), points: 0, best_result: 0, events_count: 1,
                                         events_counted: 1, tiebreak: [1])
      assert_nil facts.leader, "a leader with no points"

      @circuit.circuit_standings.create!(player: players(:player_two), points: 320, best_result: 80, events_count: 2,
                                         events_counted: 2, tiebreak: [1])
      @circuit.circuit_standings.create!(player: players(:player_three), points: 320, best_result: 200,
                                         events_count: 2, events_counted: 2, tiebreak: [2])
      leader = facts.leader
      assert_equal players(:player_three), leader.player, "the standings' order breaks the tie"
      assert leader.association(:player).loaded?
    end

    test "the next event is the soonest still to play among the listed events" do
      stage(name: "Done", start_time: 2.days.ago, state: :finished)
      later = stage(name: "Later", start_time: 20.days.from_now)
      stage(name: "Draft", start_time: 5.days.from_now, state: :draft)
      soon = stage(name: "Soon", start_time: 9.days.from_now)

      assert_equal soon, facts.next_event
      soon.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
      assert_equal later, facts.next_event
    end

    test "an event whose date is to be announced is never the next one" do
      stage(start_time: 4.days.from_now).update_columns(date_tba: true) # rubocop:disable Rails/SkipsModelValidations

      assert_nil facts.next_event
    end

    test "the Road tickets add up the circuit's listed qualifiers" do
      stage(start_time: 5.days.from_now).update!(road_ticket_count: 4)
      stage(start_time: 9.days.from_now).update!(road_ticket_count: 2)
      stage(start_time: 12.days.from_now).update!(road_ticket_count: 7, road_excluded: true)
      stage(start_time: 14.days.from_now, state: :draft).update!(road_ticket_count: 5)

      assert_equal 6, facts.road_tickets
    end

    test "no Road tickets while the module is off" do
      stage(start_time: 5.days.from_now).update!(road_ticket_count: 4)
      Features.switch!(:road, false)

      assert_equal 0, facts.road_tickets
    end

    test "a circuit with nothing gets empty facts" do
      other = Circuit.create!(name: "Empty", event_organizer: @organizer)

      result = CardFacts.for([@circuit, other], listed)
      assert_equal CardFacts::NONE, result.fetch(other.id)
    end

    private

    def facts = CardFacts.for([@circuit], listed).fetch(@circuit.id)

    # The events the lists show (EventTickets#visible_events).
    def listed = Event.where.not(state: Tournament.states.values_at(*Event::HIDDEN_STATES))

    def stage(start_time:, name: "Stage #{SecureRandom.hex(3)}", state: :registration_open)
      Tournament.create!(name: name, event_organizer: @organizer, circuit: @circuit, state: state,
                         start_time: start_time, end_time: start_time + 8.hours)
    end
  end
end
