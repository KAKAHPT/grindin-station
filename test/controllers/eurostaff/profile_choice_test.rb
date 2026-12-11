# frozen_string_literal: true

require "test_helper"

module Eurostaff
  # Owner on staging, 2026-12-11: a site admin who also holds a role chooses, on entering, which profile to use
  # (both can change things); looking as another TO comes only after, from the site admin profile.
  class ProfileChoiceTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    setup do
      @admin = users(:admin_user)
      @final = euro_final_to(users(:player_one))
      @italy = euro_country_to(@admin, country: "IT")
      @spain = euro_country_to(users(:player_two), country: "ES")
      euro_seats(100)
      euro_pool("ES", 30)
      euro_pool("IT", 10)
      @madrid = euro_accepted(@spain, tickets: 2)
      euro_sign_in @admin
    end

    def use(profile) = patch(eurostaff_acting_path, params: { role_id: profile })

    test "on entering, an admin with a role is asked which profile to use" do
      get eurostaff_root_path
      assert_select "[data-euro-choose-profile] form", count: 2
      assert_select "[data-euro-choose-profile] button", text: I18n.t("euro.roles.site_admin")
      assert_select "[data-euro-choose-profile] button", text: @italy.label

      use("admin")
      follow_redirect!
      assert_select "[data-euro-choose-profile]", count: 0
      assert_select "[data-euro-role]", text: I18n.t("euro.roles.site_admin")
      assert_select "form[data-euro-acting] option", count: 2
    end

    test "as the site admin everything is in reach and can be changed" do
      use("admin")
      get eurostaff_events_path
      assert_select "[data-euro-entry='#{@madrid.id}']"
      assert_select "form[data-euro-view-as]"

      patch eurostaff_ticket_pool_path, params: { pool: { country: "ES", tickets: 40 } }
      assert_nil flash[:alert]
      assert_equal 40, Euro::Ledger.new.pool("ES")
    end

    test "as their own role they see and change what that role does, no more" do
      use(@italy.id)
      follow_redirect!
      assert_select "[data-euro-role]", text: @italy.label
      assert_select "[data-euro-viewing]", count: 0
      assert_select "form[data-euro-view-as]", count: 0

      get eurostaff_events_path
      assert_select "[data-euro-entry='#{@madrid.id}']", count: 0
      patch eurostaff_ticket_pool_path, params: { pool: { country: "ES", tickets: 40 } }
      assert_response :not_found
      assert_equal 30, Euro::Ledger.new.pool("ES")
    end

    test "choosing a profile stops looking as another TO; an unknown profile means the site admin" do
      use("admin")
      patch eurostaff_viewing_path, params: { role_id: @spain.id }
      use(@italy.id)
      follow_redirect!
      assert_select "[data-euro-viewing]", count: 0

      use("nonsense")
      follow_redirect!
      assert_select "[data-euro-role]", text: I18n.t("euro.roles.site_admin")
    end

    test "someone who is not an admin cannot take the site admin profile; an admin without a role is not asked" do
      delete session_path
      euro_sign_in users(:player_two)
      use("admin")
      follow_redirect!
      assert_select "[data-euro-role]", text: @spain.label
      assert_select "[data-euro-choose-profile]", count: 0

      Euro::Roles::Remove.call(by: Euro::Access.new(@admin), role: @italy)
      delete session_path
      euro_sign_in @admin
      get eurostaff_root_path
      assert_select "[data-euro-choose-profile]", count: 0
      assert_select "form[data-euro-acting]", count: 0
    end
  end
end
