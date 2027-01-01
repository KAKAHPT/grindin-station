# frozen_string_literal: true

module Organizers
  # Who plays an organizer's tournaments (Organizer mode → Community): the players of the finished tournaments they
  # created or accepted to organize together, whatever the format; leagues are left out. Unlisted tournaments and those
  # kept off the site count, since only the organizer sees this. A player is somebody with an account that is not
  # removed; who the staff added by name is only counted (added_by_name). A profile the organizer cannot open keeps its
  # name and its results in these tournaments; its country, Elo, picture and link are never read out of here.
  class Community
    Head = Data.define(:players, :came_back, :recent, :average_elo, :countries, :top_countries)
    Country = Data.define(:code, :players, :share)

    TOP_COUNTRIES = 3
    RECENT = 30.days
    # How often a player comes (Member#regularity): one tournament, 2 to 4, REGULAR or more, none for AWAY.
    REGULARITIES = %i[first returning regular away].freeze
    REGULAR = 5
    AWAY = 6.months

    attr_reader :organizer

    def initialize(organizer)
      @organizer = organizer
    end

    delegate :any?, to: :members

    # Newest first, each with when it was played (played_at, Played).
    def tournaments
      @tournaments ||= Tournament.where(state: "finished").organized_by(organizer.id)
        .select("events.*", Played.at.as("played_at")).order(Arel.sql("played_at DESC"), id: :asc).to_a
    end

    # Every player, one Member each, in no order (List orders them).
    def members = @members ||= Members.new(tournaments, visibility).to_a

    def member(player_id) = members_by_id[player_id]

    # Entries of people added by name, without an account.
    def added_by_name
      @added_by_name ||= entries.joins(:player).where(players: { user_id: nil }).count
    end

    def head
      Head.new(players: members.size, came_back: members.count(&:came_back?), average_elo: average_elo,
               recent: members.count { |member| member.last_on >= RECENT.ago.to_date },
               countries: countries.size, top_countries: countries.first(TOP_COUNTRIES))
    end

    # Most players first, of the profiles that show one; share = of those players.
    def countries
      @countries ||=
        begin
          counts = members.filter_map(&:country).tally
          total = counts.values.sum
          counts.sort_by { |code, count| [-count, code] }
            .map { |code, count| Country.new(code: code, players: count, share: count.fdiv(total)) }
        end
    end

    def average_elo
      ratings = members.filter_map(&:elo)
      ratings.sum.fdiv(ratings.size).round if ratings.any?
    end

    # { user id => account with its picture } of these members, only the profiles the organizer can open.
    def people(members)
      User.where(id: members.select(&:visible).map(&:user_id)).includes(::Rankings::Board::AVATAR).index_by(&:id)
    end

    def champions = @champions ||= Champions.new(self)

    def euro_tickets = @euro_tickets ||= EuroTickets.new(self)

    # Euro tickets of their tournaments the player holds.
    def tickets(player_id) = euro_tickets.held.fetch(player_id, 0)

    def statistics = @statistics ||= Statistics.new(self)

    # params: the Metagame page's own filters.
    def metagame(params = {}) = ::Metagame::Site.new(params, organizer: organizer)

    # The entries that count as players of these tournaments.
    def entries = EventParticipant.counted.where(event_id: tournaments.map(&:id))

    def visibility = @visibility ||= ::Profiles::Visibility.new(organizer.user)

    private

    def members_by_id = @members_by_id ||= members.index_by(&:player_id)
  end
end
