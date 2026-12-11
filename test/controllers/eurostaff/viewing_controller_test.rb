# frozen_string_literal: true

require "test_helper"

module Eurostaff
  # Owner, 2026-12-11: a site admin picks any TO and sees Eurostaff as that TO sees it, read only.
  class ViewingControllerTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(100)
      euro_pool("ES", 30)
      euro_pool("PT", 10)
      @madrid = euro_accepted(@spain, tickets: 2)
      @porto = euro_accepted(@portugal, tickets: 2)
    end

    def view_as(role) = patch(eurostaff_viewing_path, params: { role_id: role&.id })

    test "a site admin is offered every TO, and nobody else is" do
      euro_sign_in users(:admin_user)
      get eurostaff_root_path

      assert_select "form[data-euro-view-as] select[name=role_id] option", count: 5
      assert_select "form[data-euro-view-as] option[value='#{@catalunya.id}']", text: /#{users(:player_three).name}/
      assert_select "[data-euro-viewing]", count: 0

      delete session_path
      euro_sign_in users(:player_one)
      get eurostaff_root_path
      assert_select "form[data-euro-view-as]", count: 0
    end

    test "viewing as a country TO shows what that TO sees, with a read-only strip" do
      euro_sign_in users(:admin_user)
      view_as(@spain)
      assert_redirected_to eurostaff_root_path

      get eurostaff_events_path
      assert_response :success
      assert_select "[data-euro-viewing]", text: /#{users(:player_two).name}/
      assert_select "[data-euro-role]", text: /Country TO · Spain/
      assert_includes response.body, @madrid.event.name
      assert_not_includes response.body, @porto.event.name
      assert_select "form[data-euro-view-as] option[selected][value='#{@spain.id}']"
    end

    test "nothing can be changed while viewing as someone" do
      euro_sign_in users(:admin_user)
      view_as(@spain)

      assert_no_difference -> { Euro::Role.count } do
        post eurostaff_team_members_path,
             params: { member: { account: users(:player_five).email_address, role: "regional_to", region: "Madrid" } }
      end
      assert_redirected_to eurostaff_root_path
      assert_match(/read only/i, flash[:alert])

      patch eurostaff_acting_path, params: { role_id: @final.id }
      assert_match(/read only/i, flash[:alert])
    end

    test "stopping returns the admin's own reach" do
      euro_sign_in users(:admin_user)
      view_as(@catalunya)
      view_as(nil)

      get eurostaff_events_path
      assert_select "[data-euro-viewing]", count: 0
      assert_includes response.body, @porto.event.name
    end

    test "only a site admin may view as someone; an unknown or removed role is ignored" do
      euro_sign_in users(:player_one)
      view_as(@spain)
      assert_response :not_found
      get eurostaff_root_path
      assert_select "[data-euro-viewing]", count: 0

      delete session_path
      euro_sign_in users(:admin_user)
      view_as(@portugal)
      @portugal.update_columns(removed_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      get eurostaff_root_path
      assert_response :success
      assert_select "[data-euro-viewing]", count: 0

      patch eurostaff_viewing_path, params: { role_id: "nothing" }
      get eurostaff_root_path
      assert_select "[data-euro-viewing]", count: 0
    end

    test "the strip reads in every language" do
      euro_sign_in users(:admin_user)
      view_as(@spain)
      %w[en pt es].each do |locale|
        get eurostaff_root_path(locale: locale)
        assert_select "[data-euro-viewing] button"
      end
    end

    # Owner on staging, 2026-12-11: an admin who is also the Country Host TO picked their own name and could
    # change nothing.
    test "an admin's own role is not in the list, and picking it never makes them read only" do
      admin = users(:admin_user)
      own = euro_country_to(admin, country: "IT")
      euro_sign_in admin
      get eurostaff_root_path
      assert_select "form[data-euro-view-as] option[value='#{own.id}']", count: 0

      view_as(own)
      follow_redirect!
      assert_select "[data-euro-viewing]", count: 0
      patch eurostaff_acting_path, params: { role_id: own.id }
      assert_redirected_to eurostaff_root_path
      assert_nil flash[:alert]
    end
  end
end
