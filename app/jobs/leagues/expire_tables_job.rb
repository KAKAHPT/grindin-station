# frozen_string_literal: true

module Leagues
  # Closes the waiting tables that did not fill in time, and tells a league's Discord channel about each table that
  # has about 15 minutes left. Runs every minute (config/recurring.yml).
  class ExpireTablesJob < ApplicationJob
    WARN_BEFORE = 15.minutes

    def perform
      Tables::Expire.call
      warn_expiring
    end

    private

    # The tables whose last 15 minutes began within this minute: one run per minute, so each is told once.
    def warn_expiring(now = Time.current)
      last = now.beginning_of_minute + WARN_BEFORE - League::TABLE_WAIT
      tables = LeagueTable.waiting.where(created_at: (last - 1.minute)..last).where.not(created_at: last - 1.minute)
      tables.includes(league: :league_discord_link).find_each do |table|
        Discord::AnnounceJob.later(table.league, "expiring", table.id)
      end
    end
  end
end
