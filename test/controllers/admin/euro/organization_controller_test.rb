# frozen_string_literal: true

require "test_helper"

module Admin
  module Euro
    # The site admins see the same tree of the championship on Admin Euro, where every role is given.
    class OrganizationControllerTest < ActionDispatch::IntegrationTest
      include EuroCircuit

      setup do
        euro_final_to(users(:player_one))
        @spain = euro_country_to(users(:player_two), country: "ES")
        euro_regional_to(users(:player_three), parent: @spain)
        euro_pool("DE", 50)
      end

      test "a site admin sees the whole tree, with links to give the roles on Admin Euro" do
        euro_sign_in users(:admin_user)
        get admin_euro_organization_path

        assert_response :success
        assert_select "[data-admin-euro-nav] a[href='#{admin_euro_organization_path}'][aria-current='page']"
        assert_select "[data-org-host]", count: 1
        assert_select "[data-org-country]", count: 2
        assert_select "[data-org-regional]", count: 1
        assert_select "[data-org-country='DE'] a[data-org-add='country_to'][href^='#{admin_euro_roles_path}']"
      end

      test "nobody else opens it" do
        euro_sign_in users(:player_one)
        get admin_euro_organization_path

        assert_response :not_found
      end
    end
  end
end
