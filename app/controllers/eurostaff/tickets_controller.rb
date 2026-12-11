# frozen_string_literal: true

module Eurostaff
  # /eurostaff/tickets: the Final TO gives each country its tickets; a country TO shares theirs among their
  # regional TOs; a regional TO sees what they have. The sums are Euro::Ledger's.
  class TicketsController < BaseController
    def index
      @ledger = Euro::Ledger.new
      @countries = countries if access.final?
      @regionals = Euro::Role.listed(access.role.regionals.active) if access.country_to?
    end

    def pool
      return not_found unless access.final?

      answers = params.expect(pool: %i[country tickets])
      Euro::Tickets::SetPool.call(by: access, country: answers[:country], tickets: answers[:tickets])
      redirect_to eurostaff_tickets_path, notice: t("eurostaff.tickets.saved")
    end

    def share
      Euro::Tickets::SetShare.call(by: access, role: regional, tickets: params.expect(share: [:tickets])[:tickets])
      redirect_to eurostaff_tickets_path, notice: t("eurostaff.tickets.saved")
    end

    private

    def refused_path = eurostaff_tickets_path

    # The regional TOs this person may share tickets with: every one for the Final TO, their own for a country TO.
    def regional
      scope = Euro::Role.active.regional_tos
      scope = access.country_to? ? scope.where(parent_id: access.role.id) : scope.none unless access.final?
      scope.find(params.expect(:id))
    end

    # Every country with tickets or with a country TO, by name, each with its TO.
    def countries
      tos = Euro::Role.active.country_tos.includes(:user).index_by(&:country)
      (@ledger.pools.keys | tos.keys).map { |code| [code, tos[code]] }
        .sort_by { |code, _| I18n.transliterate(helpers.country_name(code)) }
    end
  end
end
