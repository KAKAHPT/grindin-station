# frozen_string_literal: true

module Admin
  module Euro
    # /admin/euro/organization: the whole championship as a tree, for the site admins.
    class OrganizationController < BaseController
      def show
        @organization = ::Euro::Organization.new
      end
    end
  end
end
