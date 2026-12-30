# frozen_string_literal: true

# What the leaderboards say in words: where a player comes from, their games on a phone, how they stand.
module RankingWordsHelper
  # "Portugal · Porto Grinders", under the name on a computer. The team only of a public profile.
  def ranking_from(user, *others)
    team = user.team.presence if user&.visibility == "public" && Features.on?(:teams)
    [(country_name(user.country) if user&.country.present?), team, *others].compact.join(" · ")
  end

  # Under the name on a phone, which has no columns: "24 games, 38% won" ("4 games, provisional" under 10 games).
  def ranking_elo_words(row)
    won = row.provisional ? t("rankings.provisional") : t("rankings.won", percent: percent(row.win_pct))
    "#{t('rankings.count_games', count: row.games)}, #{won}"
  end

  # "3 events, 1 win"
  def ranking_points_words(row)
    wins = t("rankings.count_wins", count: row.wins) if row.wins.positive?
    [t("rankings.count_events", count: row.events), wins].compact.join(", ")
  end

  # "The average Elo is 1504: you are 78 above it."
  def ranking_say(row, average) = ranking_against(row, average, "average")

  # "6th of 122, 75 above the average"; the place alone where nothing is rated.
  def ranking_me_words(standing, average)
    place = t("rankings.me.place", place: ranking_best(standing.position), count: standing.total)
    average && standing.row.respond_to?(:rating) ? "#{place}, #{ranking_against(standing.row, average, 'gap')}" : place
  end

  def ranking_against(row, average, kind)
    distance = row.rating - average
    side = { 1 => "above", -1 => "below", 0 => "level" }.fetch(distance <=> 0)
    t("rankings.me.#{kind}.#{side}", average: average, gap: distance.abs)
  end
end
