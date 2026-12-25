# frozen_string_literal: true

module Euro
  # The qualified players as the public sees them: approved tickets only, the newest first. A replaced or released
  # ticket is no longer approved, so its player leaves by itself. Nothing about payment is read here.
  class Qualified
    WITH = [{ player: :user }, :event_participant, { euro_event: :event }].freeze
    Commander = Struct.new(:name, :players, :share, keyword_init: true)

    attr_reader :country, :query, :role

    # role: the TO (a Euro::Role) whose events' tickets are listed, or nil.
    def initialize(country: nil, query: nil, role: nil)
      @country = country.to_s.upcase.presence
      @query = query.to_s.strip.presence
      @role = role
    end

    def total = @total ||= approved.count
    def filtered? = country.present? || query.present? || role.present?

    # The filtered list (country, name), for the Qualified players tab.
    def tickets = filtered.includes(WITH).order(approved_at: :desc, id: :asc)
    def latest(limit) = approved.includes(WITH).order(approved_at: :desc, id: :asc).limit(limit).to_a

    # [["ES", 12], ["PT", 4]]: every country with a qualified player, the most first.
    def by_country
      @by_country ||=
        approved.joins(:euro_event).group("euro_events.country").count
          .sort_by { |code, players| [-players, code] }
    end

    # The commanders of the qualified players of a country and TO (or of all), the most played first. Partners in either
    # order are one row; the share is of every qualified player counted, with or without a commander.
    def commanders
      @commanders ||=
        commander_names.tally
          .map { |name, players| Commander.new(name: name, players: players, share: players.fdiv(counted)) }
          .sort_by { |row| [-row.players, row.name] }
    end

    def counted = @counted ||= in_country.count

    private

    # Not of an event an admin keeps off the site.
    def approved = Ticket.approved.where(euro_event_id: Event.where(event_id: ::Event.shown.select(:id)).select(:id))

    def commander_names
      in_country.includes(:event_participant).filter_map do |ticket|
        text = ticket.event_participant&.commander_text
        text.split(%r{\s+/\s+}).map(&:squish).sort.join(" / ") if text.present?
      end
    end

    # The approved tickets of the chosen country and TO (the name kept "in_country" from before the TO filter).
    def in_country
      scope = approved
      scope = scope.joins(:euro_event) if country || role
      scope = scope.where(euro_events: { country: country }) if country
      scope = scope.where(euro_events: { role_id: role.id }) if role
      scope
    end

    def filtered
      return in_country unless query

      like = "%#{Ticket.sanitize_sql_like(query)}%"
      in_country.left_joins(player: :user).where("users.name ILIKE :q OR players.guest_name ILIKE :q", q: like)
    end
  end
end
