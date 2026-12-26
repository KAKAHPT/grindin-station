# frozen_string_literal: true

require "test_helper"

module Organizer
  # Undo Drop once the cut is out: the notice says the player is back and has no place in it.
  class UndoDropAfterTheCutTest < ActionDispatch::IntegrationTest
    test "the staff read that the cut goes on without the player" do
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
      event = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
      event.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      event.rounds.create!(type: SwissRound, number: 1)
      swiss = TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0, 3 => 0 })
      player = Result.current.find_by!(round: swiss, type: "Win").event_participant
      Registrations::Drop.call(participant: player, by: nil)
      event.reload.update!(state: :single_elimination)
      event.rounds.reload.max_by(&:number).update!(published: true)

      patch organizer_tournament_event_participant_path(event, player),
            params: { event_participant: { dropped: "false" } }

      assert_equal I18n.t("flash.notice.drop_undone_outside_cut", name: player.name), flash[:notice]
    end
  end
end
