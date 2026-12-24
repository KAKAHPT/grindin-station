# frozen_string_literal: true

# Standings search box (tournament and league standings): narrows the rows to the players whose name holds the typed
# text, ignoring case and accents, while every row keeps its real place.
module StandingsSearchHelper
  # The rows whose name matches the query (all rows when it is blank).
  def standings_matching(rows, query)
    needle = standings_search_key(query)
    return rows if needle.empty?

    rows.select { |row| standings_search_key(standings_search_text(row)).include?(needle) }
  end

  # The shown name, plus the account's own when the event shows Discord names (PlayerNames).
  def standings_search_text(row)
    real = row.real_name if row.respond_to?(:real_name)
    real && real != row.name ? "#{row.name} #{real}" : row.name
  end

  # Each row's place in the full order, by id, so a filtered list still shows the real rank.
  def standings_places(rows) = rows.each_with_index.to_h { |row, index| [row.id, index + 1] }

  # The signed-in player's own standing for the event header, from the first round on: [entry, place, players], or nil
  # for a visitor, a player not in the event, before the start, or while the event hides its standings. The final
  # position once the event is over.
  def my_event_standing(event, participant)
    return if participant.nil? || event.standings_hidden?
    return if event.state.in?(%w[registration_open registration_closed])

    order = Standings::Places.call(event)
    at = order.index(participant.id) or return
    [participant, (event.finished? && participant.final_position) || (at + 1), order.size]
  end

  # Columns the tournament standings can be ordered by, with the order a first click gives.
  STANDINGS_SORTS = { "rank" => "asc", "player" => "asc", "points" => "desc", "win" => "desc", "owr" => "desc",
                      "omw" => "desc", "gw" => "desc", "ogw" => "desc", "beaten" => "desc", "unique" => "desc" }.freeze

  # The order asked for in the address: [column, direction], the rank ascending unless both are known.
  def standings_sort
    key = params[:sort].to_s.presence_in(STANDINGS_SORTS.keys) || "rank"
    [key, params[:dir].to_s.presence_in(%w[asc desc]) || STANDINGS_SORTS.fetch(key)]
  end

  # The rows in that order; equal values keep the standings' order. A player without a figure yet comes last.
  def standings_sorted(rows, key, dir)
    return dir == "asc" ? rows : rows.reverse if key == "rank"

    turn = dir == "asc" ? 1 : -1
    sorted = rows.each_with_index.sort_by { |row, at| [standings_sort_value(row, key), at * turn] }.map(&:first)
    dir == "asc" ? sorted : sorted.reverse
  end

  # A column header as a link: it orders by that column, or turns the order round when already ordered by it.
  def standings_sort_link(key, label, sort)
    active = sort.first == key
    dir = active ? (%w[asc desc] - [sort.last]).first : STANDINGS_SORTS.fetch(key)
    # From the page's own address and parameters only: url_for would read ?host= as another site's.
    query = request.query_parameters.slice("q", "locale").merge("sort" => key, "dir" => dir)
    link_to "#{request.path}?#{query.to_query}",
            class: "standings-sort", data: { standings_sort: key, on: (sort.last if active) } do
      label
    end
  end

  private

  # Without accents ("Rúben", "Ødegård"); a letter with no Latin twin (Cyrillic, Japanese) stays as it is, where
  # transliterate alone makes every one of them the same "?".
  def standings_search_key(text)
    plain = text.to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/, "")
    plain.gsub(/[^[:ascii:]]/) { |letter| I18n.transliterate(letter, replacement: letter) }.downcase.squish
  end

  def standings_sort_value(row, key)
    case key
    when "player" then standings_search_key(row.name)
    when "win" then row.win_rate || -1
    else row.standing_columns[key.to_sym] || -1
    end
  end
end
