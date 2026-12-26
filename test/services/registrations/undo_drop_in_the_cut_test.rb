# frozen_string_literal: true

require "test_helper"

module Registrations
  # A qualified player who pressed Drop by mistake before the cut was drawn gets their seat back while the cut's round
  # still waits to be published (live tests, 2026-12-26).
  class UndoDropInTheCutTest < ActiveSupport::TestCase
    setup do
      @t = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
      @t.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      @t.rounds.create!(type: SwissRound, number: 1)
      swiss = TournamentBuilder.play_round!(@t, winners: { 1 => 0, 2 => 0, 3 => 0 })
      @winner = Result.current.find_by!(round: swiss, type: "Win").event_participant
      Drop.call(participant: @winner, by: nil)
      @t.reload.update!(state: :single_elimination)
    end

    test "back in the waiting cut round" do
      assert_not_includes seated, @winner.id

      UndoDrop.call(participant: @winner)

      assert_includes seated, @winner.id
      assert_equal 4, seated.size
      assert_equal 2, @t.rounds.count
    end

    test "who did not make the cut comes back without its tables being drawn again" do
      player = @t.event_participants.where.not(id: seated + [@winner.id]).first
      player.update!(dropped: true)
      round = cut

      UndoDrop.call(participant: player)

      assert_equal round, cut
    end

    test "a bye of the cut who drops and returns changes nothing" do
      event = to_the_cut(players: 24, cut: 10)
      round = Round.where(event_id: event.id).order(:number).last
      bye = round.results.grep(Advance).first.event_participant
      Drop.call(participant: bye, by: nil)

      UndoDrop.call(participant: bye.reload)

      assert_equal round, Round.where(event_id: event.id).order(:number).last
    end

    test "a cut table's winner who dropped before the next round was drawn gets the place back" do
      event = to_the_cut(players: 64, cut: 16)
      round = Round.where(event_id: event.id).order(:number).last
      round.update!(published: true, started_at: Time.current)
      round.pods.each do |pod|
        Results::Apply.call(pod: pod, type: "Win", winner: pod.event_participants.first)
      end
      winner = round.pods.first.event_participants.first
      Drop.call(participant: winner, by: nil)
      Round.find(round.id).close!
      final = -> { Round.where(event_id: event.id).order(:number).last.seatings.pluck(:event_participant_id) }
      assert_not_includes final.call, winner.id

      UndoDrop.call(participant: winner.reload)

      assert_includes final.call, winner.id
    end

    test "once the cut is out its tables stay" do
      cut.update!(published: true)
      before = seated

      UndoDrop.call(participant: @winner)

      assert_equal before, seated
      assert_not @winner.reload.dropped?
    end

    test "who dropped after the cut was drawn kept the seat: nothing is drawn again" do
      player = EventParticipant.find(seated.first)
      Drop.call(participant: player, by: nil)
      round = cut

      UndoDrop.call(participant: player)

      assert_equal round, cut
    end

    private

    def to_the_cut(players:, cut:)
      event = TournamentBuilder.build(players: players, organizer: event_organizers(:standard_organizer))
      event.update_columns(swiss_rounds_count: 1, top_cut_size: cut) # rubocop:disable Rails/SkipsModelValidations
      event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(event, winners: (1..(players / 4)).index_with { 0 })
      event.reload.update!(state: :single_elimination)
      event
    end

    def cut = Round.where(event_id: @t.id).order(:number).last
    def seated = cut.seatings.pluck(:event_participant_id).sort
  end
end
