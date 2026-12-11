# frozen_string_literal: true

module Eurostaff
  # /eurostaff/organization: the championship as a tree. The Country Host TO (and site admins) see all of it, a
  # country TO who is above them and their own country below. A regional TO has nobody under them and no page.
  class OrganizationController < BaseController
    before_action :require_tree

    def show
      @organization = self.class.tree(access)
      @country_tos = access.final? ? Euro::Role.active.country_tos.includes(:user).to_a : []
    end

    # What the viewer sees of the tree: the whole of it, or their own country.
    def self.tree(access) = Euro::Organization.new(country: (access.role.country unless access.final?))

    private

    def require_tree = (not_found unless access.final? || access.country_to?)
  end
end
