# frozen_string_literal: true

module Discord
  # Keeps the Discord names events show current (owner, 2026-12-22): for the events whose Player names show the
  # Discord name and that are still on (not finished or canceled, or finished in the last week), asks Discord for the
  # current username of each linked player not checked in the last 12 hours. Hourly, and at once when an organizer
  # picks a Discord choice. Stops at Discord's rate limit or when Discord cannot be reached; the next run goes on.
  class RefreshNamesJob < ApplicationJob
    queue_as :default

    RECHECK = 12.hours
    RECENT = 7.days
    PER_RUN = 200
    # Tournament and League share these numbers in events.state.
    FINISHED = Tournament.states.fetch("finished")
    CANCELED = Tournament.states.fetch("canceled")

    def perform
      return if Discord.bot_token.empty?

      client = Client.new
      due.each { |identity| refresh(client, identity) }
    rescue RateLimited, Unavailable
      nil
    end

    private

    def due
      Identity.where(provider: "discord")
        .where("identities.name_checked_at IS NULL OR identities.name_checked_at < ?", RECHECK.ago)
        .where(user_id: Player.where(id: EventParticipant.where(event_id: events).select(:player_id)).select(:user_id))
        .order(Arel.sql("identities.name_checked_at NULLS FIRST")).limit(PER_RUN)
    end

    def events
      Event.where.not(player_names: "name")
        .where("events.state NOT IN (:done) OR (events.state = :finished AND events.end_time >= :since)",
               done: [FINISHED, CANCELED], finished: FINISHED, since: RECENT.ago).select(:id)
    end

    def refresh(client, identity)
      name = client.user(identity.uid)["username"].to_s.strip
      identity.update_columns({ name: name.presence || identity.name, name_checked_at: Time.current }) # rubocop:disable Rails/SkipsModelValidations
    rescue Refused
      identity.update_columns(name_checked_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
