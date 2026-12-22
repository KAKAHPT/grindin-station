# frozen_string_literal: true

require "test_helper"

module Organizer
  # The desk's pages read their event from the address only (general review, 2026-12-22).
  class DeskAddressTest < ActionDispatch::IntegrationTest
    setup do
      user = users(:player_one)
      mine = EventOrganizer.create!(user: user, name: "Mine")
      @league = League.create!(name: "My league", event_organizer: mine, state: :registration_open,
                               start_time: 1.day.from_now, end_time: 1.month.from_now)
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => 0 })
      EventStaff.create!(event: @tournament, user: user, role: "caster")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    test "the staff member reads the tournament at its own address" do
      get organizer_tournament_round_path(@tournament, @round)
      assert_response :success
    end

    test "a league address never reaches the tournament" do
      base = "/organizer/leagues/#{@league.id}"
      borrowed = { tournament_id: @tournament.id }
      pod = @round.pods.first
      player = @tournament.event_participants.first
      before = [Round.count, Result.count, EventParticipant.count, player.reload.attributes]

      requests = [
        [:get, "#{base}/rounds/#{@round.id}"], [:patch, "#{base}/rounds/#{@round.id}"],
        [:delete, "#{base}/rounds/#{@round.id}"],
        [:post, "#{base}/rounds/#{@round.id}/pods/#{pod.id}/results"],
        [:patch, "#{base}/rounds/#{@round.id}/seatings/swap"],
        [:get, "#{base}/event_participants"], [:post, "#{base}/event_participants"],
        [:patch, "#{base}/event_participants/#{player.id}"]
      ]
      requests.each do |verb, path|
        public_send(verb, path, params: borrowed.merge(round: { action: "publish" }, result: { type: "Draw" },
                                                       event_participant: { dropped: true }))
        assert_response :not_found, "#{verb} #{path}"
      end
      assert_equal before, [Round.count, Result.count, EventParticipant.count, player.reload.attributes]
    end
  end
end
