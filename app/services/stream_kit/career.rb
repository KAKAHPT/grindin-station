# frozen_string_literal: true

module StreamKit
  # A player's tournaments on Grindin Station for the Player screen: {events, won, cuts, rate, games, seats: [[seat,
  # win rate, games], …]}; nil for an account that hides its results or has none yet.
  class Career
    KEPT = 15.minutes

    def self.for(user_id)
      return if user_id.blank?

      Rails.cache.fetch(["stream_kit/career", user_id], expires_in: KEPT, skip_nil: true) { new(user_id).to_h }
    end

    def initialize(user_id)
      @user = User.find_by(id: user_id)
    end

    def to_h # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
      return unless @user&.profile_visible_to?(nil) && @user.show_results?

      rows = Profiles::History.call(user: @user).select { |row| row.kind == "tournament" && row.event.multiplayer? }
      return if rows.empty?

      summary = Profiles::Summary.call(rows)
      seats = seats(rows)
      { events: summary.events, won: summary.wins, cuts: summary.top_cuts, rate: summary.win_rate,
        games: seats.sum(&:last), seats: seats }
    end

    private

    # Swiss games only, where the seats are drawn fairly; seats 1 to 4.
    def seats(rows) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
      games = rows.flat_map { |row| row.swiss_games.to_a }.select { |seat, result| seat && result != :bye }
      by_seat = games.group_by(&:first)
      (1..4).map do |seat|
        played = by_seat.fetch(seat, [])
        won = played.count { |_, result| result == :win }
        [seat, played.empty? ? nil : (won * 100.0 / played.size).round, played.size]
      end
    end
  end
end
