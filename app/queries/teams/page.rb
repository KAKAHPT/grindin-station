# frozen_string_literal: true

module Teams
  # What a team's public page (/teams/:slug) shows to one viewer (nil: a visitor). The figures count every player in the
  # team now and every finished tournament they played, before joining too, as the Teams Rank does; not the leagues.
  # Names, Elo, next events, results and commanders are only of whom the viewer may see (Members). A fixed number of
  # queries whatever the players and events.
  class Page
    # win_rate and conversion in whole percents, average_elo rounded; each nil without what it is made of.
    Figures = Data.define(:tournaments, :win_rate, :average_elo, :conversion, :wins, :finals, :top_cuts)
    Rank = Data.define(:place, :season, :points)
    Coming = Data.define(:event, :who)
    Placing = Data.define(:member, :event, :players, :place)
    Commander = Data.define(:name, :tournaments, :art)

    RESULTS = 20
    COMMANDERS = 3

    attr_reader :team

    def initialize(team, viewer = nil)
      @team = team
      @people = Members.new(team, viewer)
    end

    def members = @people.to_a

    # Somebody hides their results or their profile and nobody else has a tournament: the totals would be theirs alone,
    # so there are no figures, rank, results nor commanders.
    def results_private?
      return @results_private if defined?(@results_private)

      showing = @people.showing_results
      @results_private = (@people.player_ids - showing).any? && history.values_at(*showing).all?(&:empty?)
    end

    def figures
      return if results_private? || rows.empty?

      @figures ||=
        begin
          summary = Profiles::Summary.call(rows)
          Figures.new(tournaments: rows.uniq { |row| row.event.id }.size, average_elo: @people.average_elo,
                      conversion: summary.conversion_rate,
                      **summary.to_h.slice(:win_rate, :wins, :finals, :top_cuts))
        end
    end

    # The team's line in the Teams Rank of the newest season it has points in; nil with the rankings off.
    def rank
      return @rank if defined?(@rank)

      season = season_with_points if Features.on?(:rankings) && !results_private?
      @rank = season && rank_of(season)
    end

    # Tournaments and leagues not over yet where somebody the viewer may see plays, soonest first.
    def next_events
      @next_events ||=
        Event.where(id: going.keys).order(:start_time, :id).map do |event|
          Coming.new(event: event, who: members_among(going.fetch(event.id)))
        end
    end

    # One line per player and tournament, newest first, then the best place; who ended without a place has none.
    def results
      @results ||=
        placed.sort_by { |_, row, place| [*newest_first(row), place] }.first(RESULTS).map do |player_id, row, place|
          Placing.new(member: @people.by_player_id[player_id], event: row.event, players: row.participants,
                      place: place)
        end
    end

    def older_results? = placed.size > RESULTS

    # The most played, a commander counted once in each tournament.
    def commanders
      @commanders ||=
        top_commanders.map do |name, count|
          Commander.new(name: name, tournaments: count, art: arts[name])
        end
    end

    # Nothing to tell about the team yet.
    def empty? = figures.nil? && rank.nil? && next_events.empty?

    private

    # { player id => [History::Row] }
    def history
      @history ||= Profiles::History.of_players(@people.player_ids, events: Event.shown.where(type: "Tournament"))
    end

    def rows = history.values.flatten

    # [[player id, row, place]] of whom the viewer may read the results.
    def shown
      return [] if results_private?

      history.slice(*@people.with_results).flat_map { |id, rows| rows.map { |row| [id, row, row.position] } }
    end

    def placed = @placed ||= shown.select(&:last)

    # Two tournaments of the same hour are kept apart.
    def newest_first(row) = [-row.event.start_time.to_f, row.event.id]

    # { event id => [player id] } of what is not over yet.
    def going
      @going ||=
        EventParticipant.enrolled
          .where(player_id: @people.named, event_id: Event.listed.visible_of_both.not_over.select(:id))
          .pluck(:event_id, :player_id).group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    end

    def members_among(player_ids) = @people.by_player_id.values_at(*(@people.named & player_ids))

    # [[name, tournaments]], a pair named as in the newest one.
    def top_commanders
      @top_commanders ||=
        begin
          played = shown.map(&:second).sort_by { |row| newest_first(row) }.uniq { |row| [row.pair, row.event.id] }
          Profiles::Summary.call(played).commanders.first(COMMANDERS)
        end
    end

    def arts = @arts ||= CommanderArt.for(top_commanders.map(&:first))

    # Losses take no points away, so a team has points where one of its lines does.
    def season_with_points
      RankingContribution.where(team: @team.name, format: Rankings::Board::DEFAULT_PLAY, points: 1..).maximum(:season)
    end

    def rank_of(season)
      rows = Rankings::Board.new({ season: season }).teams_board
      index = rows.index { |row| row.team == @team.name }
      Rank.new(place: index + 1, season: season, points: rows[index].points) if index
    end
  end
end
