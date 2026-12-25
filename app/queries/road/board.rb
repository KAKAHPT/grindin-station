# frozen_string_literal: true

module Road
  # What the Road to Euro page reads (owner, 2026-12-16). Listed = a visible multiplayer tournament with tickets, not
  # taken off (Road::Due.qualifiers). The figures always read the whole Road; `country` narrows the events and the
  # champions by the event's country, the qualified players and the latest holders by the player's.
  class Board
    PER_PAGE = 50
    NEWEST = Arel.sql("COALESCE(events.end_time, events.start_time) DESC NULLS LAST")

    attr_reader :country

    # A winner's commanders as the Metagame names them: split on " / ", sorted, so partners in either order are one.
    def self.names(entry) = entry.commander_text.to_s.split(%r{\s+/\s+}).map(&:squish).compact_blank.sort

    # An organizer's tickets on the Road (their listed qualifiers): tickets, given, still to give on the played
    # ones; nil when they have none.
    def self.organizer_figures(organizer) = new.organizer_figures(organizer)

    # The ?country= filter as a two-letter code, or nil.
    def self.country_code(value) = (value.to_s.upcase if value.to_s.match?(/\A[a-z]{2}\z/i))

    def initialize(country: nil)
      @country = self.class.country_code(country)
    end

    # The whole Road, whatever the country: events (and still to play), tickets, tickets given (and still to give on
    # the played ones), different people qualified (a guest is one person).
    def figures
      return @figures if @figures

      @figures = { events: listed.count, to_play: upcoming_of(listed).count, tickets: ticket_total(listed),
                   given: tickets_of(listed).count, to_give: to_give, qualified: people }
    end

    def organizer_figures(organizer)
      scope = listed.where(id: Event.organized_by(organizer.id).select(:id))
      return unless scope.exists?

      { tickets: ticket_total(scope), given: tickets_of(scope).count, to_give: to_give(scope) }
    end

    # Not finished and its day still to come (or TBA): soonest first, TBA last.
    def upcoming
      @upcoming ||= rows(upcoming_of(by_country).order(:date_tba, :start_time, :name))
    end

    # Finished, or its day has passed (a past one not finished has no winner yet): newest first.
    def played
      @played ||= rows(played_of(by_country).order(NEWEST, :name))
    end

    # The winner (final place 1) of a played row, or nil.
    def winner(event) = winners[event.id]

    # Players registered (waiting list left out), by event id.
    def players(event) = counts[event.id].to_i

    # The commanders that won the finished qualifiers: [{names:, wins:, share:}], most wins first; partners in either
    # order are one row; winners without a commander are left out.
    def champions
      @champions ||=
        begin
          names = finished_winners.map { |entry| self.class.names(entry) }.compact_blank
          names.tally.map { |row, wins| { names: row, wins: wins, share: wins.fdiv(names.size) } }
            .sort_by { |row| [-row[:wins], row[:names].join(" / ")] }
        end
    end

    # The latest tickets given, newest first.
    def latest(limit) = holders.reorder(created_at: :desc, number: :asc).limit(limit).to_a

    # The tickets of the listed qualifiers held by players of the country (all with no country): the Qualified tab's
    # count.
    def qualified_count = @qualified_count ||= filtered_holders.count

    # Each event list counted without loading it (the figures of Upcoming · Played), and both together (the tab's).
    def upcoming_count = @upcoming_count ||= upcoming_of(by_country).count
    def played_count = @played_count ||= played_of(by_country).count
    def events_count = upcoming_count + played_count

    # One row per ticket of a listed qualifier: newest event first, then by number, fifty a page. A page that is not
    # a number is the first, one past the end the last.
    def qualified(page:)
      last = [(qualified_count.to_f / PER_PAGE).ceil, 1].max
      page = page.to_s.to_i.clamp(1, last)
      { rows: holders.reorder(NEWEST, :event_id, :number).page(page).per(PER_PAGE), total: qualified_count }
    end

    # Countries that have a row on a tab: [[code, count]], most first.
    def event_countries = most_first(listed.where.not(country: [nil, ""]).group(:country).count)

    def player_countries = most_first(all_holders.where.not(users: { country: nil }).group("users.country").count)

    # Tournaments a site admin took off (any country), newest first.
    def excluded
      Due.qualifiers.unscope(where: :road_excluded).where(road_excluded: true).visible.order(start_time: :desc).to_a
    end

    private

    # Unlisted events stay off the page (owner, 2026-12-17).
    def listed = Due.qualifiers.visible.listed

    def by_country = country ? listed.where(country: country) : listed

    # Not finished, and to be played (a date to come or to be announced) or being played (Event#road_over?).
    def upcoming_of(scope)
      scope.where.not(state: "finished")
        .where("events.state IN (:playing) OR events.date_tba OR " \
               "COALESCE(events.end_time, events.start_time) >= :today",
               playing: playing_states, today: Date.current.beginning_of_day)
    end

    def played_of(scope)
      scope.where("events.state = :finished OR (events.state NOT IN (:playing) AND NOT events.date_tba AND " \
                  "COALESCE(events.end_time, events.start_time) < :today)",
                  finished: Tournament.states.fetch("finished"), playing: playing_states,
                  today: Date.current.beginning_of_day)
    end

    def playing_states = Tournament.states.values_at("swiss", "single_elimination")

    def tickets_of(scope) = RoadTicket.where(event_id: scope.select(:id))

    def ticket_total(scope) = scope.sum(:road_ticket_count).to_i

    def to_give(scope = listed) = [ticket_total(played_of(scope)) - tickets_of(played_of(scope)).count, 0].max

    def people
      tickets_of(listed).joins(event_participant: :player).distinct
        .count(Arel.sql("COALESCE(players.user_id::text, players.id::text)"))
    end

    def rows(scope)
      scope.includes(:road_tickets).to_a
    end

    def winners
      @winners ||= EventParticipant.where(event_id: played.map(&:id), final_position: 1)
        .includes(player: :user).index_by(&:event_id)
    end

    def counts
      @counts ||= EventParticipant.counted.where(event_id: (upcoming + played).map(&:id))
        .group(:event_id).count
    end

    def finished_winners
      EventParticipant.where(event_id: by_country.where(state: "finished").select(:id), final_position: 1)
    end

    def most_first(counts) = counts.sort_by { |code, count| [-count, code] }

    # Every ticket of a listed qualifier, with its event, player and (for a player with an account) user joined.
    def all_holders
      RoadTicket.joins(:event, event_participant: :player).joins("LEFT JOIN users ON users.id = players.user_id")
        .where(event_id: listed.select(:id))
    end

    def filtered_holders = country ? all_holders.where(users: { country: country }) : all_holders

    def holders = filtered_holders.includes(:event, event_participant: { player: :user })
  end
end
