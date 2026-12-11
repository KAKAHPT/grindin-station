# frozen_string_literal: true

module Eurostaff
  # /eurostaff: the viewer's role and the championship's figures. The waiting lists arrive with events and tickets.
  class OverviewController < BaseController
    def show
      @role_counts = Euro::Role.active.group(:role).count
      @regionals = access.country_to? ? access.role.regionals.active.count : 0
    end
  end
end
