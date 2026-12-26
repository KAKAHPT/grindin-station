# frozen_string_literal: true

module Feeds
  # A public profile for who has a key: {name, profile, results: [{name, url, kind, start, place, players, wins, losses,
  # draws, madeCut, commander}]}, the finished events /p/:handle shows, newest first. results is nil while the player
  # keeps them off the profile. The commander only where the event shows commanders; never a decklist.
  class PlayerResults
    def self.call(user, base_url:)
      results = Profiles::History.call(user: user).map { |row| result(row, base_url) } if user.show_results?
      { name: user.display_name, profile: PublicProfiles.new(base_url).of(user), results: results }
    end

    def self.result(row, base_url)
      event = row.event
      path = event.is_a?(League) ? "leagues" : "t"
      { name: event.name, url: "#{base_url}/#{path}/#{event.slug}", kind: row.kind, start: Feeds.iso(event.start_time),
        place: row.position, players: row.participants, wins: row.wins, losses: row.losses, draws: row.draws,
        madeCut: row.made_cut, commander: (row.commander if event.show_commanders_in_standings) }
    end
  end
end
