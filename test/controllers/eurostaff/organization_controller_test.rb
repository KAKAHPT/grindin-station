# frozen_string_literal: true

require "test_helper"

module Eurostaff
  # Owner, 2026-12-11: a page that shows how the championship is organized (who is above, who is below, how many
  # are under each), for the Country Host TO (everything) and each country TO (their own country).
  class OrganizationControllerTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    setup do
      @host = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(400)
      { "ES" => 60, "PT" => 40, "DE" => 50 }.each { |country, tickets| euro_pool(country, tickets) }
      euro_accepted(@spain, tickets: 6)
    end

    test "the Country Host TO sees the whole tree and gives the roles from it" do
      euro_sign_in users(:player_one)
      get eurostaff_organization_path

      assert_response :success
      assert_select "nav a[href='#{eurostaff_organization_path}']"
      assert_select "[data-org-host]", count: 1
      assert_select "[data-org-country]", count: 3
      assert_select "[data-org-country='ES'] [data-org-tickets]", text: %r{6\s*/\s*60}
      assert_select "[data-org-regional='#{@catalunya.id}']", text: /Catalunya/
      assert_select "[data-org-country='DE'][data-org-vacant]"
      assert_select "[data-org-host] a[data-org-add='country_to']"
      assert_select "[data-org-country='DE'] a[data-org-add='country_to'][href*='DE']"
      assert_select "[data-org-country='ES'] a[data-org-add='regional_to'][href*='#{@spain.id}']"
      assert_select "[data-org-regional='#{@catalunya.id}'] form[action='#{eurostaff_team_member_path(@catalunya)}']"
    end

    # Owner, 2026-12-11: the roles are given inside the tree's page too, with the same form as Team.
    test "the Country Host TO gives a country TO from the Organization page and comes back to it" do
      euro_organizer(users(:player_five))
      euro_sign_in users(:player_one)
      get eurostaff_organization_path
      assert_select "form[data-euro-add-member] input[name='from'][value='organization']"
      assert_select "form[data-euro-add-member] select[name='member[role]'] option[value='country_to']"

      post eurostaff_team_members_path,
           params: { from: "organization",
                     member: { account: users(:player_five).email_address, role: "country_to", country: "DE" } }
      assert_redirected_to eurostaff_organization_path
      assert ::Euro::Role.active.country_tos.exists?(country: "DE", user: users(:player_five))

      post eurostaff_team_members_path,
           params: { from: "organization",
                     member: { account: "nobody@example.com", role: "country_to", country: "FR" } }
      assert_response :unprocessable_content
      assert_select "[data-euro-organization]"
      assert_select "[data-role-errors]"
    end

    test "a country TO adds regional TOs from the Organization page, nothing else" do
      euro_sign_in users(:player_two)
      get eurostaff_organization_path
      assert_select "form[data-euro-add-member]"
      assert_select "form[data-euro-add-member] select[name='member[role]']", count: 0
    end

    test "a link of the tree opens the Team form already filled" do
      euro_sign_in users(:player_one)
      get eurostaff_team_path(member: { role: "regional_to", country: "ES", parent_id: @spain.id })

      assert_select "select[name='member[role]'] option[selected][value='regional_to']"
      assert_select "select[name='member[parent_id]'] option[selected][value='#{@spain.id}']"
    end

    test "a country TO sees who is above and only their own country below" do
      euro_sign_in users(:player_two)
      get eurostaff_organization_path

      assert_response :success
      assert_select "[data-org-host]", text: /#{users(:player_one).name}/
      assert_select "[data-org-country]", count: 1
      assert_select "[data-org-country='ES']"
      assert_select "a[data-org-add='country_to']", count: 0
      assert_select "[data-org-country='ES'] a[data-org-add='regional_to']"
    end

    test "with the switches off nobody but the site admin gives roles from the tree" do
      Euro::Permissions.set!(:final_to_manages_roles, false)
      euro_sign_in users(:player_one)
      get eurostaff_organization_path

      assert_response :success
      assert_select "a[data-org-add]", count: 0
      assert_select "[data-org-regional] form", count: 0
      assert_select "form[data-euro-add-member]", count: 0
    end

    test "removing a regional TO from the tree comes back to the tree" do
      euro_sign_in users(:player_one)
      delete eurostaff_team_member_path(@catalunya), params: { from: "organization" }

      assert_redirected_to eurostaff_organization_path
      assert_not_nil @catalunya.reload.removed_at
    end

    test "a regional TO and a person without a role have no such page" do
      euro_sign_in users(:player_three)
      get eurostaff_organization_path
      assert_response :not_found

      euro_sign_in users(:player_five)
      get eurostaff_organization_path
      assert_response :not_found
    end

    test "a site admin looking as a country TO sees that TO's tree" do
      euro_sign_in users(:admin_user)
      patch eurostaff_viewing_path, params: { role_id: @spain.id }
      get eurostaff_organization_path

      assert_select "[data-org-country]", count: 1
    end
  end
end
