# frozen_string_literal: true

module Teams
  # A team's players as one viewer may see them. Who is in the team sees everybody; anybody else, whoever's profile they
  # may open (User#profile_visible_to?). A player who keeps their results off shows them to nobody but themself.
  class Members
    # user is nil for a profile the viewer may not see: nothing about it leaves here. handle: of the profile to open,
    # nil when it would not open. elo: the all-time cEDH rating, nil without a rated game or with the rankings off.
    Member =
      Data.define(:user, :handle, :captain, :elo) do
        def named? = user.present?
      end

    def initialize(team, viewer)
      @team = team
      @viewer = viewer
      @visibility = Profiles::Visibility.new(viewer)
    end

    # The captain first, then by who came first.
    def to_a = by_user_id.values

    # Ids of every player in the team, whoever looks.
    def player_ids = players.values

    # Ids of the players the viewer may see.
    def named = players.select { |user_id, _| by_user_id.fetch(user_id).named? }.values

    # Ids of the players whose results the viewer may read, one by one.
    def with_results = named & players.values_at(*users.select { |user| results_shown?(user) }.map(&:id))

    # Nobody in the team shows their results.
    def results_off? = users.none?(&:show_results?)

    # { player id => Member }
    def by_player_id = @by_player_id ||= players.to_h { |user_id, id| [id, by_user_id.fetch(user_id)] }

    def average_elo = ratings.any? ? ratings.values.sum.fdiv(ratings.size).round : nil

    private

    def users = @users ||= @team.roster.map(&:user)

    # { user id => player id } in the members' order.
    def players
      @players ||=
        begin
          ids = Player.where(user_id: users.map(&:id)).pluck(:user_id, :id).to_h
          users.filter_map { |user| [user.id, ids[user.id]] if ids.key?(user.id) }.to_h
        end
    end

    def by_user_id = @by_user_id ||= users.to_h { |user| [user.id, member(user)] }

    def member(user)
      open = @visibility.open?(user)
      return Member.new(user: nil, handle: nil, captain: false, elo: nil) unless open || inside?

      Member.new(user: user, handle: (user.handle if open), captain: @team.owned_by?(user),
                 elo: ratings[players[user.id]]&.round)
    end

    def inside? = @viewer.present? && users.include?(@viewer)

    def results_shown?(user) = user.show_results? || user == @viewer

    # { player id => rating }
    def ratings
      @ratings ||=
        if Features.on?(:rankings)
          EloRating.where(player_id: player_ids, season: nil, play: Rankings::Board::DEFAULT_PLAY, games: 1..)
            .pluck(:player_id, :rating).to_h
        else
          {}
        end
    end
  end
end
