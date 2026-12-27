# frozen_string_literal: true

module Profiles
  # The bar of events per month (owner, 2026-12-27), for a player (gold = won) and a judge (gold = head judge): the
  # months up to the newest event, each with its events, the gold ones first.
  # dated: [[Date, gold, name], ...] -> [[first day of the month, [[gold, name], ...]], ...], empty without events.
  module Months
    COUNT = 24
    # What the page lets one pick; it opens on the first.
    SPANS = [6, 12, 24].freeze

    def self.of(dated)
      by_month = dated.group_by { |date, _gold, _name| date.beginning_of_month }
      last = by_month.keys.max or return []
      (0...COUNT).reverse_each.map do |back|
        month = last << back
        [month, by_month.fetch(month, []).map { |_date, gold, name| [gold, name] }.sort_by { |gold, _| gold ? 0 : 1 }]
      end
    end
  end
end
