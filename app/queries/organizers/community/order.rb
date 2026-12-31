# frozen_string_literal: true

module Organizers
  class Community
    # The players by one column, one way or the other. Level ones by their last tournament, newest first, then by name;
    # whoever has nothing in the column comes last whichever way it goes.
    class Order
      # Each column with the order its first click gives.
      SORTS = { "tournaments" => "desc", "player" => "asc", "country" => "asc", "regularity" => "asc", "elo" => "desc",
                "last" => "desc", "best" => "asc", "euro" => "desc" }.freeze

      VALUES = {
        "tournaments" => ->(row) { row.tournaments },
        "player" => ->(row) { key(row.name) },
        "country" => ->(row) { row.country && key(I18n.t("profiles.countries.#{row.country}", default: row.country)) },
        "regularity" => ->(row) { REGULARITIES.index(row.regularity) },
        "elo" => ->(row) { row.elo },
        "last" => ->(row) { row.last_on },
        "best" => ->(row) { row.position && [row.position, -row.field] },
        "euro" => ->(row, community) { community.tickets(row.player_id) }
      }.freeze

      # A name without capitals or accents, to order and to search by.
      def self.key(text)
        plain = text.to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/, "")
        plain.gsub(/[^[:ascii:]]/) { |letter| I18n.transliterate(letter, replacement: letter) }.downcase
      end

      attr_reader :sort, :dir

      def initialize(community, sort, dir)
        @community = community
        @sort = sort.presence_in(SORTS.keys) || "tournaments"
        @dir = dir.presence_in(%w[asc desc]) || SORTS.fetch(@sort)
      end

      def call(rows)
        groups = level(rows).group_by { |row| value(row) }
        nothing = groups.delete(nil).to_a
        groups = groups.sort_by(&:first)
        groups.reverse! if dir == "desc"
        groups.flat_map(&:last) + nothing
      end

      private

      def level(rows) = rows.sort_by { |row| [-row.last_on.jd, self.class.key(row.name), row.player_id] }

      def value(row)
        read = VALUES.fetch(sort)
        read.arity == 2 ? read.call(row, @community) : read.call(row)
      end
    end
  end
end
