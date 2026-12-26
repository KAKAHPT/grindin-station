# frozen_string_literal: true

require "test_helper"

module Organizer
  # A page left open still has its buttons after somebody else took the event further. The button must not take the
  # event where its page did not say (live tests, 2026-12-26).
  class OldPageStepsTest < ActionDispatch::IntegrationTest
    setup do
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
      @t = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @t.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      @swiss = @t.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(@t, winners: { 1 => 0, 2 => 0 })
    end

    test "Finish without cut, pressed on the swiss page after the cut was made, leaves the cut being played" do
      move_to("single_elimination")
      assert_predicate @t.reload, :single_elimination?

      move_to("finished")

      assert_predicate @t.reload, :single_elimination?
      assert_empty @t.event_participants.where.not(final_position: nil)
      assert_equal I18n.t("flash.alert.cut_already_made"), flash[:alert]
    end

    test "Finish without cut still finishes an event whose cut was not made" do
      move_to("finished")

      assert_predicate @t.reload, :finished?
    end

    test "Undo on a finished tournament takes nothing back and says to reopen it first" do
      final = play_the_final
      assert_predicate @t.reload, :finished?
      champion = @t.event_participants.find_by!(final_position: 1)

      delete organizer_tournament_round_path(@t, final)

      assert Round.exists?(final.id)
      assert_predicate @t.reload, :finished?
      assert_equal champion, @t.event_participants.find_by!(final_position: 1)
      assert_equal I18n.t("rounds.cannot_undo_finished"), flash[:alert]
    end

    test "reopened, its last round can be undone as before" do
      final = play_the_final
      patch reopen_organizer_tournament_path(@t)

      delete organizer_tournament_round_path(@t, final)

      assert_not Round.exists?(final.id)
      assert_predicate @t.reload, :swiss?
    end

    private

    def move_to(state) = patch(organizer_tournament_path(@t), params: { tournament: { state: state } })

    def play_the_final
      move_to("single_elimination")
      final = @t.rounds.reload.max_by(&:number)
      final.update!(published: true, started_at: Time.current)
      Results::Apply.call(pod: final.pods.sole, type: "Win", winner: final.pods.sole.event_participants.last)
      patch organizer_tournament_round_path(@t, final), params: { round: { action: "close" } }
      final
    end
  end
end
