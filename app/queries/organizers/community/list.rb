# frozen_string_literal: true

module Organizers
  class Community
    # The Players tab as its address asks for it: q (the name, accents ignored), country, regularity and seen filter,
    # sort and dir order (Order), page. Unknown values are ignored. What a hidden profile keeps to itself is nil on its
    # row, so no filter finds it and no order places it.
    class List
      PER_PAGE = 25
      SEEN = { "30d" => 30.days, "3m" => 3.months, "6m" => 6.months, "1y" => 1.year }.freeze

      delegate :sort, :dir, to: :@order

      def initialize(community, params)
        @community = community
        @given = params.to_h.symbolize_keys.transform_values(&:to_s)
        @order = Order.new(community, @given[:sort], @given[:dir])
      end

      def filters
        @filters ||= { q: @given[:q].to_s.squish.presence,
                       country: @given[:country].to_s.upcase.presence_in(@community.countries.map(&:code)),
                       regularity: @given[:regularity].presence_in(REGULARITIES.map(&:to_s)),
                       seen: @given[:seen].presence_in(SEEN.keys) }
      end

      # Every match, in order.
      def rows = @rows ||= @order.call(@community.members.select { |row| match?(row) })

      # A page that is not a number is the first, one past the end the last.
      def page
        last = [rows.size.fdiv(PER_PAGE).ceil, 1].max
        Kaminari.paginate_array(rows).page(@given[:page].to_i.clamp(1, last)).per(PER_PAGE)
      end

      # The players "Select all" chooses.
      def ids = rows.first(::Community::MOST).map(&:player_id)

      # [[code, players]], most first, of the profiles that show their country.
      def countries = @community.countries.map { |row| [row.code, row.players] }

      private

      def match?(row) = named?(row) && from?(row) && comes?(row) && seen?(row)
      def named?(row) = needle.empty? || Order.key(row.name).include?(needle)
      def from?(row) = filters[:country].nil? || row.country == filters[:country]
      def comes?(row) = filters[:regularity].nil? || row.regularity.to_s == filters[:regularity]
      def seen?(row) = filters[:seen].nil? || row.last_on >= SEEN.fetch(filters[:seen]).ago.to_date

      def needle = @needle ||= Order.key(filters[:q])
    end
  end
end
