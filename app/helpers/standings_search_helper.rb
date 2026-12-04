# frozen_string_literal: true

# Standings search box (tournament and league standings): narrows the rows to the players whose name holds the typed
# text, ignoring case and accents, while every row keeps its real place.
module StandingsSearchHelper
  # The rows whose name matches the query (all rows when it is blank).
  def standings_matching(rows, query)
    needle = standings_search_key(query)
    return rows if needle.empty?

    rows.select { |row| standings_search_key(row.name).include?(needle) }
  end

  # Each row's place in the full order, by id, so a filtered list still shows the real rank.
  def standings_places(rows) = rows.each_with_index.to_h { |row, index| [row.id, index + 1] }

  private

  def standings_search_key(text) = I18n.transliterate(text.to_s).downcase.squish
end
