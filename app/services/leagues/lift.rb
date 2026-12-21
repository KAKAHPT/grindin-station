# frozen_string_literal: true

module Leagues
  # Ends a league player's suspension at once (Suspend), audited and told to the player.
  class Lift
    def self.call(league:, participant:, by:)
      return participant unless participant.suspended? && participant.event_id == league.id

      participant.update!(suspended_until: nil, suspension_reason: nil)
      Audit.record(:league_player_unsuspended, actor: by, subject: participant, event: league,
                                               participant_id: participant.id)
      Notify.create_for([participant.player&.user_id], kind: "league_suspension_lifted", subject: participant)
      participant
    end
  end
end
