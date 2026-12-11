# frozen_string_literal: true

module Eurostaff
  # /eurostaff/tickets: the Final TO gives each country its tickets; a country TO shares theirs among their
  # regional TOs; a regional TO sees what they have. The sums are Euro::Ledger's.
  class TicketsController < BaseController
    def index
      @ledger = Euro::Ledger.new
      @by_to = params[:by] == "to"
      @countries = countries if access.final?
      @regionals = Euro::Role.listed(access.role.regionals.active) if access.country_to?
    end

    def pool
      return not_found unless access.final?

      answers = params.expect(pool: %i[country tickets add])
      Euro::Tickets::SetPool.call(by: access, country: answers[:country], tickets: answers[:tickets],
                                  add: answers[:add])
      redirect_to refused_path, notice: t("eurostaff.tickets.saved")
    end

    # The season's total of tickets (the Final's seats), for whoever may change the seats.
    def total
      return not_found unless access.can?(:change_seats)

      Euro::Tickets::SetTotal.call(by: access, tickets: params.expect(season: [:tickets])[:tickets])
      redirect_to refused_path, notice: t("eurostaff.tickets.saved")
    end

    def share
      Euro::Tickets::SetShare.call(by: access, role: regional, tickets: params.expect(share: [:tickets])[:tickets])
      redirect_to eurostaff_tickets_path, notice: t("eurostaff.tickets.saved")
    end

    private

    # Back to the view the Final TO was on (by country, or by country TO).
    def refused_path = eurostaff_tickets_path(by: ("to" if params[:by] == "to"))

    # The regional TOs this person may share tickets with: every one for the Final TO, their own for a country TO.
    def regional
      scope = Euro::Role.active.regional_tos
      scope = access.country_to? ? scope.where(parent_id: access.role.id) : scope.none unless access.final?
      scope.find(params.expect(:id))
    end

    # Every country with tickets or with a country TO, by name, each with its TO; by country TO, only the
    # countries that have one, by the TO's name.
    def countries
      rows = Euro::Role.country_rows(@ledger.pools.keys)
      return rows.select(&:last).sort_by { |_, to| I18n.transliterate(to.user.name).downcase } if @by_to

      rows.sort_by { |code, _| I18n.transliterate(helpers.country_name(code)) }
    end
  end
end
