# frozen_string_literal: true

require "test_helper"

module Organizer
  # Owner, 2026-12-09: on the day, the staff must see who paid the league's entry and mark it, as on a tournament's
  # roster. Only when the league has a price.
  class LeaguePaidTest < ActionDispatch::IntegrationTest
    setup do
      @organizer = event_organizers(:standard_organizer)
      @league = LeagueBuilder.build(players: 3, organizer: @organizer)
      @league.update_columns(price: 10) # rubocop:disable Rails/SkipsModelValidations
      @players = @league.event_participants.order(:created_at).to_a
    end

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    test "the Players tab says who paid and the organizer marks a player paid, then undoes it" do
      sign_in @organizer.user
      get organizer_league_path(@league, tab: "players")
      assert_select "[data-league-roster] [data-roster-player] [data-paid=false]", 3
      assert_select "[data-league-roster] [data-unpaid-count]", text: /3/

      patch paid_participant_organizer_league_path(@league, participant_id: @players[0].id), params: { paid: "1" }
      assert_redirected_to organizer_league_path(@league, tab: "players")
      assert_predicate @players[0].reload, :paid?

      get organizer_league_path(@league, tab: "players")
      assert_select "[data-roster-player='#{@players[0].id}'] [data-paid=true]"
      assert_select "[data-league-roster] [data-unpaid-count]", text: /2/

      patch paid_participant_organizer_league_path(@league, participant_id: @players[0].id), params: { paid: "0" }
      assert_not @players[0].reload.paid?
    end

    test "a free league shows nothing about payment" do
      @league.update_columns(price: 0) # rubocop:disable Rails/SkipsModelValidations
      sign_in @organizer.user
      get organizer_league_path(@league, tab: "players")
      assert_select "[data-paid]", 0
      assert_select "[data-unpaid-count]", 0
    end

    test "a scorekeeper marks paid; a caster cannot" do
      scorekeeper = users(:player_two)
      @league.event_staff.create!(user: scorekeeper, role: "scorekeeper")
      sign_in scorekeeper
      patch paid_participant_organizer_league_path(@league, participant_id: @players[1].id), params: { paid: "1" }
      assert_predicate @players[1].reload, :paid?

      caster = users(:player_three)
      @league.event_staff.create!(user: caster, role: "caster")
      sign_in caster
      patch paid_participant_organizer_league_path(@league, participant_id: @players[2].id), params: { paid: "1" }
      assert_not @players[2].reload.paid?
    end
  end
end
