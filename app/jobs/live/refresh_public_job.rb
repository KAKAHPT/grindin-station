# frozen_string_literal: true

module Live
  # Refreshes an event's public pairings or standings pages, or its Judge Centers, for everybody watching, a few seconds
  # after a table changed: many tables reporting together are one refresh, whoever reported (a refresh reloads the
  # whole page).
  class RefreshPublicJob < ApplicationJob
    DELAY = 4.seconds

    def self.key(event_id, page) = "live:public_refresh:#{page}:#{event_id}"

    # One waiting refresh per event and page. Adapters that cannot delay (the inline one in development) run it
    # right away instead of failing the caller.
    def self.schedule!(event_id, page, cache: Rails.cache)
      return unless cache.write(key(event_id, page), true, unless_exist: true, expires_in: DELAY + 30.seconds)

      set(wait: DELAY).perform_later(event_id, page)
    rescue NotImplementedError
      perform_later(event_id, page)
    rescue StandardError
      cache.delete(key(event_id, page)) # nothing waits: the next table's change must ask again
      raise
    end

    # The key goes first: a change from here on asks for another refresh.
    def perform(event_id, page)
      Rails.cache.delete(self.class.key(event_id, page))
      case page
      when "pairings" then LiveBroadcasts.refresh_pairings(event_id)
      when "standings" then LiveBroadcasts.refresh_standings(event_id)
      when "judges" then LiveBroadcasts.refresh_judge_tools(event_id)
      end
    end
  end
end
