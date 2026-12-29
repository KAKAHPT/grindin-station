# frozen_string_literal: true

module Circuits
  # A circuit's points rules (circuits.points_rules, set by its organizer): one table for every event ("fixed") or one
  # per field size ("by_size"), each paying 1st, 2nd–4th and the rest of the top cut; participation points for those
  # who played without a place; the best X results; the split final. Defaults: cEDH PT Nationals 2026.
  class Rules
    MODES = %w[fixed by_size].freeze
    POINTS = %w[first second_to_fourth rest_of_cut].freeze
    # Ceilings well under circuit_standings' decimal(10,2), so a typo is refused instead of overflowing a rebuild.
    MAX_POINTS = 100_000
    MAX_PLAYERS = 10_000
    # Bronze to Diamond: more would not fit the circuit's page. Refused by the circuit when its points change.
    MAX_TIERS = 5

    DEFAULT = {
      "mode" => "by_size",
      "tiers" => [
        { "name" => "Bronze", "min_players" => 1, "first" => 1000, "second_to_fourth" => 50, "rest_of_cut" => 20 },
        { "name" => "Silver", "min_players" => 25, "first" => 1000, "second_to_fourth" => 100, "rest_of_cut" => 40 },
        { "name" => "Gold", "min_players" => 40, "first" => 1000, "second_to_fourth" => 200, "rest_of_cut" => 80 }
      ],
      "participation" => 1,
      "best_results" => 3,
      "split_final" => true
    }.freeze

    attr_reader :mode, :tiers, :participation, :best_results, :errors

    def self.default_fixed_tier = DEFAULT["tiers"][1].merge("name" => "", "min_players" => 1)

    def initialize(hash)
      hash = (hash || {}).to_h.deep_stringify_keys
      @errors = []
      @mode = read_mode(hash["mode"])
      @tiers = read_tiers(Array(hash["tiers"]))
      @participation = number(hash["participation"], "participation")
      @best_results = read_best_results(hash["best_results"])
      @split_final = ActiveModel::Type::Boolean.new.cast(hash["split_final"]) || false
    end

    def valid? = errors.empty?

    def split_final? = @split_final

    # The table for an event of `field` players: the largest tier it reaches.
    def tier_for(field) = tiers.rfind { |tier| field >= tier[:min_players] } || tiers.first

    def to_h
      {
        "mode" => mode,
        "tiers" => tiers.map { |tier| tier.transform_keys(&:to_s) },
        "participation" => participation,
        "best_results" => best_results,
        "split_final" => split_final?
      }
    end

    private

    def read_mode(value)
      mode = value.to_s
      @errors << "mode" unless MODES.include?(mode)
      mode
    end

    # Blank: every event counts.
    def read_best_results(value) = value.blank? ? nil : number(value, "best_results", min: 1, max: MAX_PLAYERS)

    def read_tiers(rows)
      @errors << "tiers" if rows.empty?
      rows = rows.first(1) if mode == "fixed"
      tiers = rows.map.with_index { |row, index| read_tier(row.to_h.stringify_keys, index) }
      check_sizes(tiers)
      tiers.sort_by { |tier| tier[:min_players].to_i }
    end

    # In fixed mode the one table covers every field size.
    def read_tier(row, index)
      size = mode == "fixed" ? 1 : number(row["min_players"], "tiers.#{index}.min_players", min: 1, max: MAX_PLAYERS)
      tier = { name: row["name"].to_s.strip.first(30), min_players: size }
      POINTS.each { |key| tier[key.to_sym] = number(row[key], "tiers.#{index}.#{key}") }
      tier
    end

    def check_sizes(tiers)
      sizes = tiers.pluck(:min_players)
      @errors << "tiers.duplicate" if sizes.uniq.size != sizes.size
      @errors << "tiers.lowest" if tiers.any? && sizes.compact.min != 1
    end

    # Whole numbers only: a blank or a word is an error, never a silent 0.
    def number(value, field, min: 0, max: MAX_POINTS)
      integer = value.is_a?(Integer) ? value : Integer(value.to_s.strip, 10, exception: false)
      return integer if integer&.between?(min, max)

      @errors << field
      0
    end
  end
end
