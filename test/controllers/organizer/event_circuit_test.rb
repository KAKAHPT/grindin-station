# frozen_string_literal: true

require "test_helper"

module Organizer
  # An event joins a circuit both ways: from the tournament or league form, or from the circuit page (its New
  # tournament / New league open the form with the circuit chosen). Only the organizer's own circuits are offered.
  class EventCircuitTest < ActionDispatch::IntegrationTest
    setup do
      @organizer = users(:organizer_user)
      post session_path, params: { session: { email_address: @organizer.email_address, password: "password123" } }
      @mine = Circuit.create!(name: "My circuit", event_organizer: event_organizers(:standard_organizer))
      rival = User.create!(name: "Rival", email_address: "rival-circuit@example.com", password: "password123")
      @theirs = Circuit.create!(name: "Their circuit", event_organizer: EventOrganizer.create!(user: rival))
    end

    teardown { Features.settings = nil }

    test "the tournament form offers the organizer's own circuits, styled like the other fields" do
      get new_organizer_tournament_path

      assert_select "select.field-input[name='tournament[circuit_id]'] option[value=?]", @mine.id
      assert_select "select[name='tournament[circuit_id]'] option[value=?]", @theirs.id, count: 0
    end

    test "the league form's circuit list is styled like the other fields" do
      get new_organizer_league_path

      assert_select "select.field-input[name='league[circuit_id]'] option[value=?]", @mine.id
    end

    test "a tournament saved with a circuit joins it; another organizer's circuit is refused" do
      tournament = events(:small_tournament)

      patch organizer_tournament_path(tournament), params: { tournament: { circuit_id: @mine.id } }
      assert_equal @mine, tournament.reload.circuit

      patch organizer_tournament_path(tournament), params: { tournament: { circuit_id: @theirs.id } }
      assert_equal @mine, tournament.reload.circuit
    end

    test "the circuit page opens New tournament and New league with the circuit chosen" do
      get organizer_circuit_path(@mine)

      assert_select "a[data-circuit-new=tournament][href=?]", new_organizer_tournament_path(circuit_id: @mine.id)
      assert_select "a[data-circuit-new=league][href=?]", new_organizer_league_path(circuit_id: @mine.id)

      get new_organizer_tournament_path(circuit_id: @mine.id)
      assert_select "select[name='tournament[circuit_id]'] option[selected][value=?]", @mine.id

      get new_organizer_league_path(circuit_id: @mine.id)
      assert_select "select[name='league[circuit_id]'] option[selected][value=?]", @mine.id
    end

    test "another organizer's circuit in the address is not chosen" do
      get new_organizer_tournament_path(circuit_id: @theirs.id)

      assert_select "select[name='tournament[circuit_id]'] option[selected]", count: 0
    end

    test "no circuit field while the circuits module is paused" do
      Features.settings = Features::NAMES.index_with(true).merge(circuits: false)

      get new_organizer_tournament_path

      assert_select "select[name='tournament[circuit_id]']", count: 0
    end
  end
end
