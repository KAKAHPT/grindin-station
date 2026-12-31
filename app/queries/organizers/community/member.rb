# frozen_string_literal: true

module Organizers
  class Community
    # One player and what they did in these tournaments: how many, the first and the last day (where each was), the best
    # place with how many played there. country, elo and handle are nil on a profile the organizer cannot open.
    Member =
      Data.define(:player_id, :user_id, :name, :handle, :visible, :country, :elo, :tournaments, :first_on, :last_on,
                  :position, :field, :best_event) do
        def came_back? = tournaments > 1

        # Whether there is a profile to open.
        def profile? = handle.present?

        # One of REGULARITIES: away (none in six months) wins over how many they played.
        def regularity
          return :away if last_on < AWAY.ago.to_date
          return :first if tournaments == 1

          tournaments < REGULAR ? :returning : :regular
        end
      end
  end
end
