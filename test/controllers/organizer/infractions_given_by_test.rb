# frozen_string_literal: true

require "test_helper"

module Organizer
  # Every penalty records the judge who gave it (judge profile, 2026-12-09): the judge view counts them.
  class InfractionsGivenByTest < ActionDispatch::IntegrationTest
    test "an infraction given by a judge records that judge" do
      tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      round = tournament.rounds.create!(type: SwissRound, number: 1)
      judge = users(:player_two)
      EventStaff.create!(event: tournament, user: judge, role: "judge")
      post session_path, params: { session: { email_address: judge.email_address, password: "password123" } }

      assert_difference -> { Infraction.count }, 1 do
        post organizer_tournament_infractions_path(tournament), params: {
          infraction: { player_id: tournament.event_participants.first.player_id, pod_id: round.pods.first.id,
                        kind: "game_play_errors", category: "missed_trigger", penalty: "warning",
                        description: "Missed a trigger" }
        }
      end
      assert_equal judge, Infraction.last.given_by
    end
  end
end
