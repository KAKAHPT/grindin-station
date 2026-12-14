# frozen_string_literal: true

module Leagues
  module Tables
    # A seated player reports their own win ("win") or a draw ("draw") at a full table, from the league page or
    # from Discord: the game closes at once or, in a league that asks for it, waits for another player's
    # confirmation. The others at the table are told (to confirm it, or to flag a mistake) and the league's pages
    # refresh. Returns true when the game closed.
    module Report
      TYPES = { "win" => "Win", "draw" => "Draw" }.freeze

      def self.call(table:, participant:, result:) # rubocop:disable Metrics/AbcSize -- the report, the notices to the table and the refresh, as the controller did
        type = TYPES.fetch(result.to_s) { raise Results::NotAllowed, "invalid_type" }
        pod = table.pod || raise(NotAllowed, "not_in_play")
        raise NotAllowed, "already_reported" if pod.pending_result

        Results::Report.call(pod: pod, participant: participant, type: type, winner: (participant if type == "Win"))
        closed = pod.reload.finished?
        others = pod.users.where.not(id: participant.player.user_id).pluck(:id)
        Notify.create_for(others, kind: closed ? "league_result_reported" : "league_confirm_result", subject: pod)
        Turbo::StreamsChannel.broadcast_refresh_later_to(table.league, :tables)
        closed
      end
    end
  end
end
