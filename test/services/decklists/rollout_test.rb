# frozen_string_literal: true

require "test_helper"

module Decklists
  # Deploy day of Moxfield decks (2026-12-09): one bell notice to every player of events not yet finished.
  class RolloutTest < ActiveSupport::TestCase
    setup do
      SiteSetting.where(key: Rollout::DONE_KEY).delete_all
      Event.update_all(state: 5) # rubocop:disable Rails/SkipsModelValidations -- fixtures: finished, out of the way
      @open = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer),
                                      state: :registration_open)
    end

    def notices = Notification.where(kind: "decklist_public")

    test "rollout notifies players of events not finished, once" do
      assert_equal 3, Rollout.call
      assert_equal 3, notices.count
      assert_equal @open.event_participants.map(&:id).sort, notices.pluck(:subject_id).sort
      assert_equal 0, Rollout.call
      assert_equal 3, notices.count
    end

    test "rollout skips finished, draft and canceled events and guests" do
      %i[finished draft canceled].each do |state|
        TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer), state: state)
      end
      @open.event_participants.create!(player_name: "Guest only", accepted_terms: true)
      assert_equal 3, Rollout.call
    end
  end
end
