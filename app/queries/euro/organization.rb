# frozen_string_literal: true

module Euro
  # The championship as a tree (owner, 2026-12-11): the Country Host TO, each country with its country TO, and the
  # regional TOs under them. Every line counts what is at it and under it: the accepted events and their tickets,
  # beside the tickets it holds (the Final's seats, a country's pool, a regional TO's share). With `country:` it
  # is that country's own tree, for its country TO.
  class Organization
    Line = Struct.new(:role, :events, :used, :total, keyword_init: true)
    Country =
      Struct.new(:code, :role, :regionals, :events, :used, :total, keyword_init: true) do
        def name = I18n.t("profiles.countries.#{code}", default: code)
      end

    def initialize(country: nil, ledger: Ledger.new)
      @country = country
      @ledger = ledger
    end

    def whole? = @country.nil?

    def hosts
      @hosts ||=
        roles.fetch("final_to", []).map do |role|
          Line.new(role: role, events: countries.sum(&:events), used: countries.sum(&:used), total: @ledger.seats)
        end
    end

    # Every country that holds tickets or has a country TO, by name.
    def countries = @countries ||= codes.map { |code| country_row(code) }.sort_by(&:name)

    # How many people hold each role in this tree; the hosts count only in the whole one.
    def people
      { final_to: whole? ? hosts.size : 0, country_to: countries.count(&:role),
        regional_to: countries.sum { |country| country.regionals.size } }
    end

    def size = people.values.sum
    # Countries with tickets and nobody to run them yet.
    def vacant = countries.count { |country| country.role.nil? }

    private

    def codes
      return [@country] unless whole?

      @ledger.chart.map(&:first) | country_tos.keys
    end

    def country_row(code)
      role = country_tos[code]
      under = regionals_of(role)
      Country.new(code: code, role: role, regionals: under, events: events_of(role) + under.sum(&:events),
                  used: used_by(role) + under.sum(&:used), total: @ledger.pool(code))
    end

    def regionals_of(parent)
      return [] unless parent

      roles.fetch("regional_to", []).select { |role| role.parent_id == parent.id }.map do |role|
        Line.new(role: role, events: events_of(role), used: used_by(role), total: role.tickets)
      end
    end

    def country_tos = @country_tos ||= roles.fetch("country_to", []).index_by(&:country)
    def events_of(role) = role ? accepted.fetch(role.id, 0) : 0
    def used_by(role) = role ? @ledger.used(role) : 0
    def accepted = @accepted ||= Event.in_circuit.accepted.group(:role_id).count

    def roles
      @roles ||= Role.active.includes(:user).sort_by { |role| [role.region.to_s, role.user.name] }.group_by(&:role)
    end
  end
end
