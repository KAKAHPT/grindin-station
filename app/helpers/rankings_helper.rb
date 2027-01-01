# frozen_string_literal: true

module RankingsHelper
  # The tables there are, in order (the top bar's menu and the page's tabs).
  def ranking_boards = Features.on?(:teams) ? RankingsController::TABS : RankingsController::TABS - ["teams"]

  QUERY_KEYS = %w[season country organizer play team q tab all].freeze

  # The /rankings URL of the current query with changes merged in (nil values drop a key); filter changes reset all=1.
  def rankings_url(changes = {})
    query = request.query_parameters.slice(*QUERY_KEYS).merge(changes.stringify_keys).compact_blank
    rankings_path(**query.symbolize_keys)
  end

  def rankings_filter_fields(board, tab) # rubocop:disable Metrics/AbcSize,Metrics/MethodLength -- one entry per filter
    seasons = board.seasons
    season = board.filters[:season].to_s
    [
      [:q, :search, t(rankings_search_label(tab)), board.filters[:q]],
      [:season, :segment, seasons.map do |year|
        [year.to_s, year.to_s]
      end + [[t("rankings.filters.all_time"), "all"]], season,
       t("rankings.filters.season")],
      (if board.plays.many?
         [:play, :select, play_options(board.plays, board.filters[:play]), board.filters[:play],
          t("rankings.filters.format")]
       end),
      [:country, :select, [[t("rankings.filters.all_countries"), ""]] + board.countries.map do |code|
        [country_name(code), code]
      end,
       board.filters[:country], t("rankings.filters.country")],
      [:organizer, :select, [[t("rankings.filters.all_organizers"), ""]] + board.organizers, board.filters[:organizer],
       t("rankings.filters.organizer")],
      (if Features.on?(:teams)
         [:team, :select, [[t("rankings.filters.all_teams"), ""]] + board.teams.map do |team|
           [team, team]
         end, board.filters[:team],
          t("rankings.filters.team")]
       end)
    ].compact
  end

  def rankings_search_label(tab)
    return "rankings.filters.search_player" unless Features.on?(:teams)

    tab == "teams" ? "rankings.filters.search_team" : "rankings.filters.search"
  end

  # [[label, value, url without it]] for the active filters (the season and the format
  # only when they are not the default ones).
  def rankings_chips(board) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/MethodLength,Metrics/PerceivedComplexity -- one chip per filter
    filters = board.filters
    chips = []
    season = filters[:season]
    unless season == board.default_season
      chips << [t("rankings.filters.season"), season == :all ? t("rankings.filters.all_time") : season.to_s, :season]
    end
    chips << [t("rankings.filters.country"), country_name(filters[:country]), :country] if filters[:country]
    if filters[:organizer]
      name = board.organizers.find { |_, handle| handle == filters[:organizer] }.first
      chips << [t("rankings.filters.organizer"), name, :organizer]
    end
    chips << [t("rankings.filters.format"), play_label(filters[:play]), :play] unless board.default_play?
    chips << [t("rankings.filters.team"), filters[:team], :team] if filters[:team]
    chips << [t("rankings.filters.search_chip"), filters[:q], :q] if filters[:q]
    chips.map { |label, value, key| [label, value, rankings_url(key => nil, all: nil)] }
  end

  # Links to /p/:handle when the viewer may open the profile (one query for participants-only profiles).
  def ranking_visible?(user)
    return false if user&.handle.blank?
    return user.profile_visible_to?(current_user) unless user.visibility == "participants" && authenticated?

    user.id == current_user.id || (!user.anonymized? && ranking_mates.include?(user.id))
  end

  # The viewer's own line stands on a lighter ground.
  def ranking_row_class(row) = ("rk-own" if ranking_own?(row))

  # The viewer's own line, or their team's.
  def ranking_own?(row)
    return false unless authenticated?

    row.respond_to?(:user) ? row.user&.id == current_user.id : row.team == current_user.team.presence
  end

  # A player's profile when the viewer may open it, or the team's page while there is one.
  def ranking_path_to(row, pages)
    return (team_path(pages[row.team], locale: params[:locale]) if pages[row.team]) unless row.respond_to?(:user)

    profile_path(row.user.handle, locale: params[:locale]) if ranking_visible?(row.user)
  end

  def ranking_key(row) = row.respond_to?(:player) ? row.player.id : row.team

  def ranking_initials(name) = name.split.first(2).pluck(0).join.upcase

  # { name => slug } of the listed teams that exist today, in one query.
  def ranking_team_pages(rows) = Team.where(name: rows.map(&:team)).pluck(:name, :slug).to_h

  private

  # Users who played an event with the viewer.
  def ranking_mates
    @ranking_mates ||=
      begin
        mine = EventParticipant.joins(:player).where(players: { user_id: current_user.id }).select(:event_id)
        Player.where(id: EventParticipant.where(event_id: mine).select(:player_id)).where.not(user_id: nil)
          .distinct.pluck(:user_id).to_set
      end
  end
end
