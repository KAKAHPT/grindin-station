# frozen_string_literal: true

module Feeds
  # What the API adds about a player for who has a key: nil, or for a public profile {handle, url, country, team} (team
  # while the module is on), all of it on /p/:handle for any visitor. Read each time, so a profile made private leaves
  # the next answer. Then the player's id is not given (see Standings).
  class PublicProfiles
    def initialize(base_url)
      @base_url = base_url
      @teams = Features.on?(:teams)
    end

    def of(user)
      return unless user&.handle.present? && user.profile_visible_to?(nil)

      profile = { handle: user.handle, url: "#{@base_url}/p/#{user.handle}", country: user.country }
      @teams ? profile.merge(team: user.team.presence) : profile
    end
  end
end
