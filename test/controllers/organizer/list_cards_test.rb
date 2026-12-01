# frozen_string_literal: true

require "test_helper"

module Organizer
  # My leagues and My circuits use the tournaments' card: name, the period it runs, Edit, the state (leagues).
  class ListCardsTest < ActionDispatch::IntegrationTest
    setup do
      @user = users(:organizer_user)
      post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    end

    test "a league card shows when it runs, Edit and its state" do
      dates = { start_time: Time.zone.local(2026, 12, 22, 10), end_time: Time.zone.local(2027, 3, 1, 22) }
      league = LeagueBuilder.build(players: 3, organizer: @user.event_organizer, state: :registration_open, **dates)

      get organizer_leagues_path

      card = "##{ActionView::RecordIdentifier.dom_id(league, :card)}"
      assert_select "#{card}.evc", text: /22 Dec 2026 – 1 Mar 2027/
      assert_select "#{card} a[href=?]", organizer_league_path(league), text: "Edit"
      assert_select "#{card} [data-state-chip=registration_open][data-tone=done]"
    end

    test "a circuit card shows the period from its first event to its last, or none without events" do
      circuit = circuits(:standard_circuit)
      empty = Circuit.create!(name: "Empty one", event_organizer: @user.event_organizer)
      events(:standard_tournament).update!(circuit: circuit, start_time: Time.zone.local(2026, 6, 20, 10),
                                           end_time: Time.zone.local(2026, 6, 20, 20))
      events(:finished_tournament).update!(circuit: circuit, start_time: Time.zone.local(2026, 10, 18, 10),
                                           end_time: Time.zone.local(2026, 10, 18, 20))

      get organizer_circuits_path

      card = "##{ActionView::RecordIdentifier.dom_id(circuit, :card)}"
      assert_select card, text: /20 Jun 2026 – 18 Oct 2026/
      assert_select "#{card} a[href=?]", organizer_circuit_path(circuit), text: "Edit"
      assert_select "##{ActionView::RecordIdentifier.dom_id(empty, :card)}", text: /0 events/
    end
  end
end
