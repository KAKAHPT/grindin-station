# frozen_string_literal: true

# The Judge Center serves tournaments and leagues: a tournament's is its own page and names tables by number, a
# league's is a tab of the league page and names each game's table by the game ("Game 12"), as the league pages do.
module JudgeCenterHelper
  def judge_center_path_for(event, **)
    return organizer_league_path(event, tab: "judge", **) if event.is_a?(League)

    organizer_tournament_judge_calls_path(event, **)
  end

  def judge_table_name(pod)
    return pod.round.display_name if pod.round.is_a?(LeagueGameRound)

    t("organizer.judge_calls.table", number: pod.number)
  end
end
