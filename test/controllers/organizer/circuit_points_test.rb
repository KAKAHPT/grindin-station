# frozen_string_literal: true

require "test_helper"

module Organizer
  # The circuit page's Points card: the organizer's rules, a reset to the cEDH PT defaults and the split per event.
  class CircuitPointsTest < ActionDispatch::IntegrationTest
    include CircuitEventHelper

    setup do
      @circuit = circuits(:standard_circuit)
      @event = finished_event(players: 30, cut: 10, circuit: @circuit)
      Circuits::RebuildStandings.call(@circuit)
    end

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def winner = @circuit.circuit_standings.find_by!(player_id: player_at(@event, 1))

    def rules_params(mode: "by_size", first: "500")
      tiers = Circuits::Rules::DEFAULT["tiers"].map { |tier| tier.merge("first" => first) }
      fixed = Circuits::Rules.default_fixed_tier.merge("first" => "700")
      { circuit: { points_rules: { mode: mode, participation: "2", best_results: "", split_final: "1",
                                   tiers: tiers, fixed_tier: fixed } } }
    end

    test "the page shows the Points card with the defaults and asks before saving" do
      sign_in users(:organizer_user)
      get organizer_circuit_path(@circuit)

      assert_response :success
      tier_sizes = "input[name='circuit[points_rules][tiers][][min_players]']"
      assert_select "[data-circuit-points] [data-circuit-tiers-target=rows] #{tier_sizes}", 3
      assert_select "[data-circuit-points] form[data-turbo-confirm]"
      assert_select "[data-circuit-split='#{@event.id}']", 1
    end

    test "the saved rules are edited in place, one card per tier with its points, then the extras" do
      sign_in users(:organizer_user)
      get organizer_circuit_path(@circuit)

      assert_select "[data-circuit-points] [data-circuit-tiers-target=rows] [data-tier-card]", 3
      assert_select "[data-tier-card][data-tone=bronze] input.co-tier-name[value=Bronze]"
      assert_select "[data-tier-card][data-tone=gold] input[name$='[min_players]'][value='40']"
      assert_select "[data-tier-card][data-tone=gold] input[name$='[second_to_fourth]'][value='200']"
      assert_select "[data-circuit-points] input[name='circuit[points_rules][best_results]'][value='3']"
      assert_select "[data-circuit-event='#{@event.id}'] [data-ticket-tier][data-tone=silver]",
                    text: "Silver" # 30 registered: the Silver tier
    end

    test "a fixed table shows one card for every event" do
      sign_in users(:organizer_user)
      patch points_organizer_circuit_path(@circuit), params: rules_params(mode: "fixed")
      get organizer_circuit_path(@circuit)

      assert_select "[data-circuit-tiers-target=fixed]:not([hidden]) .co-tier", 1
      assert_select "[data-circuit-tiers-target=fixed] .co-tier-name", text: I18n.t("lists.circuits.rules.every_event")
      assert_select "[data-circuit-tiers-target=fixed] input[name$='[fixed_tier][first]'][value='700']"
    end

    test "saving new rules stores them, rebuilds the standings and is audited" do
      sign_in users(:organizer_user)

      patch points_organizer_circuit_path(@circuit), params: rules_params

      assert_redirected_to organizer_circuit_path(@circuit, tab: "points")
      rules = @circuit.reload.rules
      assert_equal [500, 2, nil], [rules.tier_for(30)[:first], rules.participation, rules.best_results]
      assert_equal 500, winner.points.to_i
      assert_equal "circuit_rules_changed", AuditEvent.recent.first.action
    end

    test "fixed mode keeps one table, from its own fields" do
      sign_in users(:organizer_user)

      patch points_organizer_circuit_path(@circuit), params: rules_params(mode: "fixed")

      rules = @circuit.reload.rules
      assert_equal ["fixed", 1, 700], [rules.mode, rules.tiers.size, rules.tier_for(500)[:first]]
    end

    test "broken rules are refused with the error and change nothing" do
      sign_in users(:organizer_user)
      before = @circuit.points_rules

      patch points_organizer_circuit_path(@circuit), params: rules_params(first: "")

      assert_response :unprocessable_content
      assert_equal before, @circuit.reload.points_rules
      assert_equal 1000, winner.points.to_i
    end

    test "reset puts the cEDH PT defaults back" do
      @circuit.update!(points_rules: Circuits::Rules::DEFAULT.merge("participation" => 9))
      sign_in users(:organizer_user)

      patch points_organizer_circuit_path(@circuit), params: { reset: "1" }

      assert_equal Circuits::Rules::DEFAULT, @circuit.reload.points_rules
    end

    test "marking a split pays the final table the 2nd-4th points; unmarking pays the winner again" do
      sign_in users(:organizer_user)

      patch split_organizer_circuit_path(@circuit), params: { event_id: @event.id, split: "1" }

      assert_redirected_to organizer_circuit_path(@circuit)
      assert @event.reload.split_final
      assert_equal 100, winner.points.to_i

      patch split_organizer_circuit_path(@circuit), params: { event_id: @event.id, split: "0" }
      assert_equal 1000, winner.points.to_i
    end

    test "another organizer can change neither the rules nor a split" do
      rival = User.create!(name: "Rival", email_address: "rival-#{SecureRandom.hex(3)}@example.com",
                           password: "password123")
      EventOrganizer.create!(user: rival)
      sign_in rival
      before = @circuit.points_rules

      patch points_organizer_circuit_path(@circuit), params: rules_params
      assert_response :not_found
      patch split_organizer_circuit_path(@circuit), params: { event_id: @event.id, split: "1" }
      assert_response :not_found

      assert_equal before, @circuit.reload.points_rules
      assert_not @event.reload.split_final
    end
  end
end
