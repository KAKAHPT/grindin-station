# frozen_string_literal: true

require "test_helper"

module Tournaments
  class FinishTournamentJobTest < ActiveJob::TestCase # rubocop:disable Metrics/ClassLength
    test "job runs without errors" do
      tournament = events(:small_tournament)

      assert_nothing_raised do
        Tournaments::FinishTournamentJob.perform_now(tournament)
      end
    end

    test "job is queued with correct arguments" do
      tournament = events(:small_tournament)

      assert_enqueued_with(job: Tournaments::FinishTournamentJob, args: [tournament]) do
        Tournaments::FinishTournamentJob.perform_later(tournament)
      end
    end

    test "a word the feed refuses in the event's name keeps the result off the feed, never the event open" do
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      event.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
      event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(event, winners: { 1 => 0 })
      event.reload.update!(name: "Shit happens cEDH")

      event.update!(state: :finished)

      assert_equal (1..4).to_a, event.event_participants.pluck(:final_position).sort
      assert_empty Post.where(event: event)

      event.update!(name: "Things happen cEDH")
      Tournaments::FinishTournamentJob.perform_now(event)
      assert_equal 1, Post.where(event: event, kind: "result").count

      event.update!(name: "Shit happens cEDH")
      Tournaments::FinishTournamentJob.perform_now(event)
      assert_empty Post.where(event: event)
    end

    test "a top 4 played to the end records unique final positions, winner first, finalists 2-4" do
      tournament, final = top_four_played_to_the_end
      winner = final.seatings.find_by!(order: 2).event_participant
      finalists = final.seatings.map(&:event_participant)
      # The best-ranked non-finalist: back in the standings it must finish above the last place.
      dropped = EventParticipant.standings_for(tournament).reject { |p| p.waitlisted? || finalists.include?(p) }
        .max_by(&:rank_score)
      dropped.update!(dropped: true)
      waiting = waitlist!(tournament)

      Tournaments::FinishTournamentJob.perform_now(tournament)

      positions = tournament.event_participants.where(waitlisted: false).pluck(:id, :final_position).to_h
      assert_equal (1..16).to_a, positions.values.sort
      assert_equal 1, positions[winner.id]
      assert_equal [2, 3, 4], (finalists - [winner]).map { |p| positions[p.id] }.sort
      assert_equal 16, positions[dropped.id]
      assert_nil waiting.reload.final_position

      dropped.update!(dropped: false)
      Tournaments::FinishTournamentJob.perform_now(tournament)
      assert_equal (1..16).to_a, tournament.event_participants.where(waitlisted: false).pluck(:final_position).sort
      assert_operator dropped.reload.final_position, :<, 16
    end

    test "positions written again move the entries' time, so the site's Metagame reads the tournament again" do
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      event.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
      event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(event, winners: { 1 => 0 })
      event.reload.update!(state: :finished)
      before = event.event_participants.maximum(:updated_at)

      travel 1.minute do
        Tournaments::FinishTournamentJob.perform_now(event)
      end

      assert_operator event.event_participants.minimum(:updated_at), :>, before
    end

    test "a player who dropped before finishing a round has no final position and is not in the standings" do
      tournament, = top_four_played_to_the_end
      no_show = tournament.event_participants.create!(player_name: "Faltou", accepted_terms: true, dropped: true,
                                                      player_email: "faltou-#{SecureRandom.hex(3)}@example.com")

      Tournaments::FinishTournamentJob.perform_now(tournament)

      assert_nil no_show.reload.final_position
      assert_equal (1..16).to_a, tournament.event_participants.pluck(:final_position).compact.sort
      assert_not_includes Feeds::Standings.ranked(tournament.reload).map(&:id), no_show.id
    end

    test "circuit points are awarded from the final positions" do
      tournament, final = top_four_played_to_the_end
      circuit = circuits(:standard_circuit)
      tournament.update_columns(circuit_id: circuit.id, state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
      winner = final.seatings.find_by!(order: 2).event_participant

      Tournaments::FinishTournamentJob.perform_now(tournament.reload)

      # cEDH PT defaults, 16 players = Bronze: the winner 1000, the rest of the final 50, everyone else 1.
      assert_equal 16, circuit.circuit_standings.count
      assert_in_delta 1000.0, circuit.circuit_standings.find_by!(player: winner.player).points
      assert_equal 1000 + (3 * 50) + 12, circuit.circuit_standings.sum(:points).to_i
    end

    test "a player who reached the cut keeps their place and points after pressing Drop" do
      tournament, final = top_four_played_to_the_end
      circuit = circuits(:standard_circuit)
      tournament.update_columns(circuit_id: circuit.id, state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
      winner, loser = [2, 1].map { |seat| final.seatings.find_by!(order: seat).event_participant }
      Tournaments::FinishTournamentJob.perform_now(tournament.reload)
      place = loser.reload.final_position

      [winner, loser].each { |player| Registrations::Drop.call(participant: player, by: users(:organizer_user)) }
      Tournaments::FinishTournamentJob.perform_now(tournament.reload)

      assert_equal 1, winner.reload.final_position
      assert_equal place, loser.reload.final_position
      assert_in_delta 1000.0, circuit.circuit_standings.find_by!(player: winner.player).points
      assert_in_delta 50.0, circuit.circuit_standings.find_by!(player: loser.player).points
      tournament.update_columns(state: Tournament.states[:single_elimination]) # rubocop:disable Rails/SkipsModelValidations
      top = Feeds::Standings.ranked(tournament.reload).first(4).map(&:id)
      assert_empty [winner.id, loser.id] - top
      # The file for official reporting and the site say the same.
      rows = CSV.parse(Exports::Standings.call(tournament).delete_prefix("\uFEFF"), headers: true)
      names = top.map { |id| tournament.event_participants.find(id).name }
      assert_equal names, rows.first(4).pluck("name")
    end

    test "a top seed through the cut's first round with a bye keeps their place after pressing Drop" do
      tournament, = top_four_played_to_the_end
      seed = EventParticipant.standings_for(tournament).reject(&:reached_cut?).max_by(&:rank_score)
      cut = tournament.rounds.find_by!(type: "SingleEliminationRound")
      Result.where(event_participant: seed, round: cut).delete_all
      Advance.create!(round: cut, event_participant: seed)
      Registrations::Drop.call(participant: seed, by: users(:organizer_user))

      Tournaments::FinishTournamentJob.perform_now(tournament.reload)

      assert_operator seed.reload.final_position, :<=, 5
    end

    private

    def top_four_played_to_the_end
      tournament = TournamentBuilder.build(players: 16, organizer: event_organizers(:standard_organizer))
      tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      tournament.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(tournament, winners: { 1 => 0, 2 => 1, 3 => :draw, 4 => 3 })
      [tournament.reload, play_final!(tournament)]
    end

    # The seat-2 player wins the final (Advance); the other three are eliminated.
    def play_final!(tournament)
      final = tournament.rounds.create!(type: SingleEliminationRound, number: 2)
      final.pods.sole.seatings.each do |seating|
        result = seating.order == 2 ? Advance : Eliminated
        result.create!(round: final, event_participant_id: seating.event_participant_id)
      end
      final.update_columns(finished_at: Time.current, published: true) # rubocop:disable Rails/SkipsModelValidations
      final
    end

    def waitlist!(tournament)
      tournament.event_participants.create!(player_name: "Espera", accepted_terms: true, waitlisted: true,
                                            waitlist_position: 1,
                                            player_email: "espera-#{SecureRandom.hex(3)}@example.com")
    end
  end
end
