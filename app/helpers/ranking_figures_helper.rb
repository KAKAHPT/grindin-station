# frozen_string_literal: true

# The numbers of the leaderboards: a line's own, the places it moved and the figures beside the title.
module RankingFiguresHelper
  def ranking_number(row) = row.respond_to?(:rating) ? row.rating : row.points

  # What a line is listed by: the Elo, or the points.
  def ranking_value(number) = number.is_a?(Integer) ? number : ranking_points(number)

  # "26" or "49.5".
  def ranking_points(value) = number_with_precision(value, precision: 2, strip_insignificant_zeros: true)

  # [[key, number, label]] beside the title: who is listed, the events, the average and how far the viewer (or their
  # team) is from it.
  def ranking_figures(tab, summary, rows, standing) # rubocop:disable Metrics/CyclomaticComplexity -- one choice per figure
    return [] if rows.empty?

    average = tab == "elo" ? summary[:avg_elo] : (rows.sum(&:points) / rows.size).round
    figures = { (tab == "teams" ? "teams" : "players") => rows.size,
                (tab == "elo" ? "tournaments" : "events") => summary[:events] }
    figures.merge!(ranking_average(tab, average, standing)) if average
    figures.map { |key, number| [key, number, t("rankings.figures.#{key}", count: number)] }
  end

  # Places gained or lost with the latest event; nothing for who stayed or is new.
  def ranking_move(moved)
    return if moved.to_i.zero?

    way = moved.positive? ? "up" : "down"
    tag.span(class: "rk-#{way}", data: { move: moved }) do
      icon("caret-#{way}") + tag.span(moved.abs, "aria-hidden": true) +
        tag.span(t("rankings.moved.#{way}", count: moved.abs), class: "sr-only")
    end
  end

  # "18 players in 8 events"; for the Elo, made of tournaments only, "in 6 tournaments".
  def rankings_line(count, summary, elo:)
    events = t(elo ? "rankings.count_tournaments" : "rankings.count_events", count: summary[:events])
    t("rankings.line", players: count, events: events)
  end

  private

  def ranking_average(tab, average, standing)
    figures = { "average_#{tab == 'elo' ? 'elo' : 'points'}" => average }
    gap = standing ? (ranking_number(standing.row) - average).round : 0
    return figures if gap.zero?

    figures.merge("#{tab == 'teams' ? 'team' : 'you'}_#{gap.negative? ? 'below' : 'above'}" => gap.abs)
  end
end
