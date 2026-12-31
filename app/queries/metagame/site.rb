# frozen_string_literal: true

class Metagame
  # The site's Metagame page (/metagame): what every finished, visible cEDH tournament played (and those of another
  # format an admin counts), as one page. Each tournament is read once through Metagame and kept (cache, until the
  # tournament or an entry changes); the page adds the kept summaries up. Filters: period (a year, "3m" = the last three
  # months, "all"), country and size (at least that many players). A circuit's Metagame tab is the same page over that
  # circuit's tournaments, an organizer's Community over the tournaments they organize.
  class Site # rubocop:disable Metrics/ClassLength -- filters, options and the page's five lists
    SIZES = EventTickets::SIZES
    RECENT = "3m"
    ALL = "all"
    CHAMPIONS = 6
    VERSION = 2
    SUMS = %i[decks wins losses draws cut].freeze

    Commander = Data.define(:name, :names, :decks, :share, :wins, :losses, :draws, :cut, :move, :colors)
    Colour = Data.define(:colors, :decks, :share)
    Champion = Data.define(:event, :entry, :commander, :players)

    attr_reader :period, :country, :size

    # circuit: only that circuit's tournaments (its Metagame tab), opening on all time. organizer: only theirs, for
    # their own eyes, so those kept off the site are in it.
    def initialize(params = {}, circuit = nil, organizer: nil, **filters) # rubocop:disable Metrics/AbcSize -- one line each
      given = params.to_h.symbolize_keys.merge(filters)
      @circuit = circuit
      @organizer = organizer
      @period = given[:period].to_s.presence_in(periods) || opening_period
      @country = given[:country].to_s.upcase.presence_in(countries)
      @size = given[:size].to_i.presence_in(SIZES)
    end

    # Start years of the finished tournaments, newest first, as the period's values.
    def years = @years ||= all_events.map { |event| event.start_time.year.to_s }.uniq

    def countries = @countries ||= all_events.filter_map { |event| event.country.presence }.uniq.sort

    # The selection's tournaments, newest first.
    def events = @events ||= selected(period_range)

    # Most played first. share = of the decks with a commander; move = share now minus share in the period before
    # (nil for all time, for an organizer and when no tournament was played then).
    def commanders
      @commanders ||=
        begin
          before = previous_shares
          tally(events).map { |names, row| commander(names, row, before) }.sort_by { |row| [-row.decks, row.name] }
        end
    end

    def figures
      { events: events.size, decks: decks, commanders: commanders.size, games: games }
    end

    # The newest tournaments' winners, with their commanders.
    def champions
      @champions ||=
        begin
          latest = champion_events
          entries = EventParticipant.where(id: latest.map { |event| summary(event)[:champion] })
            .includes(player: { user: { avatar_attachment: :blob } }).index_by(&:id)
          latest.filter_map { |event| champion(event, entries[summary(event)[:champion]]) }
        end
    end

    # How many frozen decklists the selection holds, and the share of them that runs each card.
    def decklists = @decklists ||= events.sum { |event| summary(event)[:lists] }

    def cards
      @cards ||=
        events.flat_map { |event| summary(event)[:cards] }.group_by(&:first)
          .map { |name, rows| card(name, rows) }.sort_by { |card| [-card.decks, card.name] }
    end

    # Decks by their commanders' colours, of the decks whose colours are known.
    def colours
      @colours ||= colour_rows(colour_counts)
    end

    # { commander name => CommanderArt } for the pictures and the colours (unknown names are queued for a lookup).
    def arts
      @arts ||= CommanderArt.for(tally(events).keys.map { |names| names.join(" / ") } + champion_names)
    end

    private

    # The site opens on its latest year; a circuit (one season) on all time.
    def opening_period = (years.first unless @circuit) || ALL

    def periods = years + [RECENT, ALL]

    # { colours => decks } of the commanders whose colours are known.
    def colour_counts
      commanders.select { |row| row.colors.present? }.group_by(&:colors).transform_values { |rows| rows.sum(&:decks) }
    end

    def colour_rows(counts)
      total = counts.values.sum
      counts.map { |colors, count| Colour.new(colors: colors, decks: count, share: count.fdiv(total)) }
        .sort_by { |row| [-row.decks, row.colors.join] }
    end

    # rows = [name, scryfall_id, decks] of one card, one per tournament.
    def card(name, rows)
      count = rows.sum(&:last)
      Metagame::Card.new(name: name, scryfall_id: rows.filter_map { |row| row[1] }.first, decks: count,
                         share: count.fdiv(decklists))
    end

    def all_events
      @all_events ||=
        begin
          # A tournament a site admin left out (Admin → Events) counts nowhere here.
          scope = Tournament.visible.where(state: :finished, metagame_excluded: false).counting_for(:metagame)
          of_the_page(scope).order(start_time: :desc, id: :asc).to_a
        end
    end

    def of_the_page(scope)
      return scope.organized_by(@organizer.id) if @organizer

      @circuit ? scope.where(circuit_id: @circuit.id).shown_in(@circuit) : scope.shown
    end

    def selected(range)
      in_period(range).select do |event|
        (country.nil? || event.country == country) && (size.nil? || summary(event)[:players] >= size)
      end
    end

    # By the event's own day (EventTimes), as the list of years.
    def in_period(range)
      range ? all_events.select { |event| range.cover?(event.start_time.to_date) } : all_events
    end

    def period_range
      case period
      when ALL then nil
      when RECENT then 3.months.ago.to_date..
      else Date.new(period.to_i).all_year
      end
    end

    # The period of the same length right before this one.
    def previous_range
      case period
      when ALL then nil
      when RECENT then 6.months.ago.to_date...3.months.ago.to_date
      else Date.new(period.to_i - 1).all_year
      end
    end

    # { names => share } of the period before; nil when it has no tournament (or for all time). An organizer's page
    # shows no change, so the tournaments of the period before are not read for it.
    def previous_shares
      range = (previous_range unless @organizer) or return
      rows = tally(selected(range))
      total = rows.values.sum { |row| row[:decks] }
      rows.transform_values { |row| row[:decks].fdiv(total) } if total.positive?
    end

    # { names => { decks:, wins:, losses:, draws:, cut: } } over these tournaments.
    def tally(list)
      list.flat_map { |event| summary(event)[:commanders] }.each_with_object({}) do |row, sums|
        sum = (sums[row[:names]] ||= Hash.new(0))
        SUMS.each { |key| sum[key] += row[key] }
      end
    end

    def decks = @decks ||= tally(events).values.sum { |row| row[:decks] }

    def commander(names, row, before)
      name = names.join(" / ")
      share = row[:decks].fdiv(decks)
      Commander.new(name: name, names: names, share: share, move: (share - before.fetch(names, 0.0) if before),
                    colors: arts[name]&.colors.presence, **row.slice(:decks, :wins, :losses, :draws, :cut))
    end

    def champion(event, entry)
      return unless entry

      Champion.new(event: event, entry: entry, commander: summary(event)[:champion_commander],
                   players: summary(event)[:players])
    end

    # The newest tournaments whose winner registered a commander (a winner without one says nothing of the metagame).
    def champion_events = events.select { |event| summary(event)[:champion_commander] }.first(CHAMPIONS)

    def champion_names = champion_events.map { |event| summary(event)[:champion_commander] }

    # Tables played, cut tables included.
    def games
      return 0 if events.empty?

      Pod.joins(:round).where(rounds: { event_id: events.map(&:id) }).count
    end

    # One tournament's part of the page, kept until the tournament or one of its entries changes.
    def summary(event)
      (@summaries ||= {})[event.id] ||=
        Rails.cache.fetch(["site-metagame", VERSION, event.id, event.updated_at.to_i, entries_changed[event.id].to_i],
                          expires_in: 1.week) { summarize(event) }
    end

    def entries_changed
      @entries_changed ||= EventParticipant.where(event_id: all_events.map(&:id)).group(:event_id).maximum(:updated_at)
    end

    def summarize(event)
      meta = Metagame.new(event)
      winner = meta.champion
      { players: meta.players.size, champion: winner&.id,
        champion_commander: winner && commander_name(winner.commander_text),
        commanders: meta.commanders.map { |row| commander_sums(row) },
        lists: meta.decklists, cards: meta.cards.map { |card| [card.name, card.scryfall_id, card.decks] } }
    end

    def commander_sums(row)
      { names: row.names, decks: row.players, wins: row.wins, losses: row.losses, draws: row.draws, cut: row.cut }
    end

    # As Metagame names a commander: partners in name order.
    def commander_name(text) = text.to_s.split(%r{\s+/\s+}).map(&:squish).sort.join(" / ").presence
  end
end
