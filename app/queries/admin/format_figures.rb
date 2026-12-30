# frozen_string_literal: true

module Admin
  # What is played in each multiplayer format (Admin → Formats): the events played, those of the last three months,
  # those to come or being played, and the different players with an account of the played ones, as the leaderboards
  # list them. Off the site, draft and canceled events are left out. Two queries.
  class FormatFigures
    Row = Data.define(:played, :recent, :to_come, :players)
    RECENT = 3.months

    def fetch(play)
      played, recent, to_come = events.fetch(play, [0, 0, 0])
      Row.new(played: played, recent: recent, to_come: to_come, players: players.fetch(play, 0))
    end

    private

    # Event#play, in SQL.
    def play
      others = "'#{FormatCounts::OTHERS.join("', '")}'"
      Arel.sql("CASE WHEN events.game_format IN (#{others}) THEN events.game_format ELSE '#{FormatCounts::CEDH}' END")
    end

    def scope = Event.shown.visible_of_both.where(format: "multiplayer")

    def events
      @events ||=
        scope.group(play).pluck(
          play, Arel.sql("COUNT(*) FILTER (WHERE #{finished})"),
          Arel.sql("COUNT(*) FILTER (WHERE #{finished} AND events.start_time >= ?)", RECENT.ago),
          Arel.sql("COUNT(*) FILTER (WHERE events.id IN (#{scope.not_over.select(:id).to_sql}))")
        ).to_h { |name, *figures| [name, figures] }
    end

    def players
      @players ||= EventParticipant.counted.joins(:event, :player).merge(scope.where(finished))
        .where.not(players: { user_id: nil }).group(play).distinct.count(:player_id)
    end

    def finished = "events.state = #{Tournament.states.fetch('finished')}"
  end
end
