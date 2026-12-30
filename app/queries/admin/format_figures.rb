# frozen_string_literal: true

module Admin
  # What is played in each multiplayer format (Admin → Formats): the events played, those that ended in the last
  # three months, those to come or being played, and the different players with an account of the played ones. Off
  # the site, draft and canceled events are left out. Two queries a figure.
  class FormatFigures
    Row = Data.define(:played, :recent, :to_come, :players)
    RECENT = 3.months

    def fetch(play) = Row.new(**counts.transform_values { |by_play| by_play.fetch(play, 0) })

    private

    def counts
      @counts ||= { played: by_play(played), recent: by_play(played.where(end_time: RECENT.ago..)),
                    to_come: by_play(scope.not_over), players: by_play(players, :player_id) }
    end

    def players
      EventParticipant.counted.joins(:event, :player).merge(played).where.not(players: { user_id: nil }).distinct
    end

    def scope = Event.shown.visible_of_both.where(format: "multiplayer")

    def played = scope.where(state: Tournament.states.fetch("finished"))

    # Counted by Event#play: whatever is no other multiplayer format is cEDH.
    def by_play(rows, column = :all)
      others = rows.where(events: { game_format: FormatCounts::OTHERS }).group("events.game_format").count(column)
      others.merge(FormatCounts::CEDH => rows.where.not(events: { game_format: FormatCounts::OTHERS }).count(column))
    end
  end
end
