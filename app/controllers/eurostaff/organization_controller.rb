# frozen_string_literal: true

module Eurostaff
  # /eurostaff/organization: the championship as a tree. The Country Host TO (and site admins) see all of it, a
  # country TO who is above them and their own country below. A regional TO has nobody under them and no page.
  class OrganizationController < BaseController
    before_action :require_tree

    def show
      @organization = Euro::Organization.new(country: (access.role.country unless access.final?))
    end

    private

    def require_tree = (not_found unless access.final? || access.country_to?)
  end
end
