# frozen_string_literal: true

module Discord
  # The top 16 in a league's channel: after each finished game for a league set to "after_game"
  # (Leagues::SettlePod), and every day at 12:00 (config/recurring.yml, the site's time zone) for each league set to
  # "daily" that is being played (a channel that refuses is reported and skipped).
  class PostStandingsJob < ApplicationJob
    DAILY_STATES = %w[play closing closed finals].freeze

    queue_as :default

    # After a game: only for a league that wants it.
    def self.after_game(league)
      return unless league&.discord_link&.standings_post == "after_game"

      AnnounceJob.later(league, "standings")
    end

    def perform
      LeagueDiscordLink.in_use.where(standings_post: "daily").includes(:league).find_each do |link|
        post(link.league) if link.league.state.in?(DAILY_STATES)
      end
    end

    private

    # One league's channel refusing the bot (kicked, channel deleted) is noted and never stops the others.
    def post(league)
      AnnounceJob.perform_now(league.id, "standings")
    rescue Discord::Error => e
      Rails.error.report(e, handled: true, context: { league_id: league.id })
    end
  end
end
