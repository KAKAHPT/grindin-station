# frozen_string_literal: true

require "test_helper"

# What a circuit card shows for a circuit ending in a final (2026-12-17): the final while it is listed, its winner once
# played, and no query about finals for a list without one.
module Circuits
  class CardFactsFinalTest < ActiveSupport::TestCase
    setup do
      @organizer = event_organizers(:standard_organizer)
      @circuit = circuits(:standard_circuit)
    end

    test "with a final: the final while it is to play, its winner once played" do
      final = make_final
      assert_equal final, facts.final_event
      assert_nil facts.champion

      winner = EventParticipant.create!(event: final, player: players(:player_one), accepted_terms: true)
      winner.update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
      final.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
      champion = facts.champion
      assert_equal winner, champion
      assert champion.association(:player).loaded?
    end

    test "a draft or canceled final is not shown" do
      final = make_final
      %w[draft canceled].each do |state|
        final.update_columns(state: Tournament.states.fetch(state)) # rubocop:disable Rails/SkipsModelValidations
        assert_nil facts.final_event, state
      end
    end

    test "no query about finals when no circuit has one; one for the winners once there is" do
      stage(start_time: 3.days.from_now)
      assert_empty sql_of { facts }.grep(/final_position/)

      make_final.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
      assert_equal 1, sql_of { facts }.grep(/final_position/).size
    end

    private

    def facts = CardFacts.for([@circuit], listed).fetch(@circuit.id)

    # The events the lists show (EventTickets#visible_events).
    def listed = Event.where.not(state: Tournament.states.values_at(*Event::HIDDEN_STATES))

    def stage(start_time:)
      Tournament.create!(name: "Stage #{SecureRandom.hex(3)}", event_organizer: @organizer, circuit: @circuit,
                         state: :registration_open, start_time: start_time, end_time: start_time + 8.hours)
    end

    def make_final
      final = Tournament.create!(name: "The Final", event_organizer: @organizer, state: :registration_open,
                                 start_time: 40.days.from_now, end_time: 40.days.from_now + 8.hours)
      @circuit.update!(ending: "final", final_event: final, final_spots: 8)
      final
    end

    def sql_of(&block)
      queries = []
      callback = ->(*, payload) { queries << payload[:sql] }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record", &block)
      queries
    end
  end
end
