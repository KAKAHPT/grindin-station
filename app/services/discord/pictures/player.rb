# frozen_string_literal: true

module Discord
  module Pictures
    # A player's place in a league as a picture, for /me (the owner's pick C): place of how many, points, record,
    # win rate and games, the score over the league, how far the last place of the cut is, and the games the cut
    # still needs. The same standings as the league page. Public names only. In the current locale.
    class Player
      def self.png(participant) = new(participant).png

      def initialize(participant)
        @league = participant.event
        @ranked = @league.ranked_participants
        @participant = @ranked.find { |ranked| ranked.id == participant.id } || participant
      end

      def png = Render.png(svg)

      def svg
        @svg ||= Render.svg("player", **picture)
      end

      private

      def picture # rubocop:disable Metrics/AbcSize -- every value the card draws, in one place
        { initial: @participant.name.to_s.strip[0].to_s.upcase, eyebrow: Render.fit(@league.name, 48),
          place: place && I18n.t("discord.pictures.ordinal", place: place, ordinal: place.ordinalize),
          of: I18n.t("discord.pictures.of_count", count: @ranked.size, name: Render.fit(@participant.name, 22)),
          figures: figures, line: Scoring::PointWager.new(@league).history_for(@participant),
          start: @league.starting_points, cut: cut_line, progress: progress, cut_games: cut_games }
      end

      def place = @place ||= @ranked.index { |ranked| ranked.id == @participant.id }&.+(1)

      def figures
        rate = @participant.win_rate
        record = [@participant.number_of_wins, @participant.number_of_losses, @participant.number_of_draws].join("-")
        [[number(@participant.league_score), "points"], [record, "record"],
         [rate ? "#{(rate * 100).round}%" : "–", "win_rate"], [@participant.league_games.to_s, "games"]]
          .map { |value, key| [value, I18n.t("discord.pictures.kpi.#{key}")] }
      end

      # "Inside the top 16" or "Top 16 needs 1,051 · you are 130 away"; nil without a cut.
      def cut_line # rubocop:disable Metrics/AbcSize -- inside the cut, or how far its last place is
        size = @league.top_cut_size.to_i
        return unless size.positive?
        return I18n.t("discord.pictures.in_cut", size: size) if place && place <= size

        last = @ranked[size - 1] or return I18n.t("discord.pictures.in_cut", size: size)
        I18n.t("discord.pictures.to_cut", size: size, score: number(last.league_score),
                                          away: number(last.league_score.to_i - @participant.league_score.to_i))
      end

      def progress
        needed = @league.min_games_for_cut.to_i
        needed.positive? ? [@participant.league_games.fdiv(needed), 1].min : 1
      end

      def cut_games
        needed = @league.min_games_for_cut.to_i
        return I18n.t("discord.pictures.cut_done", needed: needed) if @participant.league_games >= needed

        I18n.t("discord.pictures.cut_games", played: @participant.league_games, needed: needed)
      end

      def number(value) = ActiveSupport::NumberHelper.number_to_delimited(value.to_i)
    end
  end
end
