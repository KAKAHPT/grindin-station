# frozen_string_literal: true

class Metagame
  # One tab of a Metagame page (the site's, a circuit's, a finished tournament's) as the rows to show: each item with
  # its place in the whole list, narrowed by the search, the first SHOWN until all are asked for. source answers each
  # tab's name with its items (Metagame::Site, Metagame); the first of its TABS opens by default.
  class List
    SHOWN = 20
    # Nobody reads the thousandth most played card.
    CARDS = 100
    QUERY = 100 # letters read of a search

    Row = Data.define(:place, :item)

    attr_reader :tab, :query, :tabs

    delegate :size, to: :found

    def initialize(source, tab: nil, query: nil, all: false)
      @source = source
      @tabs = source.class::TABS
      @tab = tab.presence_in(@tabs) || @tabs.first
      @query = query.to_s.first(QUERY).squish.presence
      @all = all
    end

    def rows = @rows ||= @all || tab == "top" ? found : found.first(SHOWN)

    def more? = rows.size < size

    # The commanders whose pictures the rows show.
    def commander_names
      rows.map(&:item).filter_map do |item|
        case tab
        when "commanders" then item.name
        when "winners" then item.commander
        when "top" then item.commander_text.presence
        end
      end
    end

    private

    def found
      @found ||=
        begin
          list = items.each.with_index(1).map { |item, place| Row.new(place: place, item: item) }
          list = list.select { |row| wanted?(row.item) } if query
          tab == "cards" ? list.first(CARDS) : list
        end
    end

    def wanted?(item)
      words(item).any? do |word|
        key = SearchKey.of(word)
        needles.all? { |needle| key.include?(needle) }
      end
    end

    # Each partner on its own: a phone writes "Kraum / Tymna the Weaver", without the titles.
    def needles = @needles ||= query.split("/").map { |part| SearchKey.of(part) }.compact_blank

    def items = @source.public_send(tab)

    def words(item)
      tab == "winners" ? [item.commander, item.entry.real_name, item.event.name] : [item.name]
    end
  end
end
