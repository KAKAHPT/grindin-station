# frozen_string_literal: true

require "test_helper"

module Eurostaff
  class OverviewControllerTest < ActionDispatch::IntegrationTest
    include EuroStaff

    OTHER_LANGUAGES = %w[pt es].freeze

    teardown { Features.settings = nil }

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
    end

    test "a visitor is sent to sign in, a person without a role gets not found" do
      get eurostaff_root_path
      assert_redirected_to new_session_path

      euro_sign_in users(:player_six)
      get eurostaff_root_path
      assert_response :not_found
    end

    test "with the module off the staff get not found too" do
      euro_sign_in users(:player_one)
      Features.settings = Features.launch

      get "/eurostaff"
      assert_response :not_found
    end

    test "each role opens its own view, in the three languages" do
      { player_one: "Country Host TO", player_two: "Country TO · Spain", player_three: "Regional TO · Catalunya",
        admin_user: "Site admin" }.each do |name, label|
        reset!
        euro_sign_in users(name)
        get eurostaff_root_path

        assert_response :success
        assert_select "[data-euro-role]", text: label
        OTHER_LANGUAGES.each do |locale|
          get eurostaff_root_path(locale: locale)
          assert_no_match(/translation[ _]missing/i, response.body, "#{name} #{locale}")
        end
      end
    end

    test "the Final TO sees how the tickets are spread: per country, the number and the share of the seats" do
      ::Euro::Championship.current.update!(seats: 200)
      ::Euro::CountryPool.create!(country: "ES", tickets: 50)
      ::Euro::CountryPool.create!(country: "PT", tickets: 30)
      euro_sign_in users(:player_one)
      get eurostaff_root_path

      ::Euro::CountryPool.create!(country: "FR", tickets: 5)
      get eurostaff_root_path
      assert_select "[data-euro-spread='FR'] a[data-org-add='country_to'][href=?]",
                    eurostaff_team_path(member: { role: "country_to", country: "FR" })
      assert_select "[data-euro-spread='ES'] a[data-org-add]", count: 0
      ::Euro::CountryPool.find_by!(country: "FR").destroy!
      get eurostaff_root_path

      assert_select "[data-euro-distribution] [data-euro-spread]", count: 3
      assert_select "[data-euro-distribution] [data-euro-spread]:first-of-type", text: /Spain/
      assert_select "[data-euro-spread='ES']", text: /#{@spain.user.name}/
      assert_select "[data-euro-spread='ES'] [data-tickets]", text: "50"
      assert_select "[data-euro-spread='ES'] [data-share]", text: "25%"
      assert_select "[data-euro-spread='PT'] [data-share]", text: "15%"
      assert_select "[data-euro-spread='free'] [data-tickets]", text: "120"
      assert_select "[data-euro-spread='free'] [data-share]", text: "60%"

      euro_sign_in users(:player_two)
      get eurostaff_root_path
      assert_select "[data-euro-distribution]", count: 0
    end

    test "the side menu: Team for those who have a team, Public page for who may edit it, Admin Euro for admins" do
      euro_sign_in users(:player_three)
      get eurostaff_root_path
      assert_select "[data-euro-side] a[href='#{eurostaff_team_path}']", count: 0
      assert_select "[data-euro-side] a[href^='/admin/euro']", count: 0

      reset!
      euro_sign_in users(:player_two)
      get eurostaff_root_path
      assert_select "[data-euro-side] a[href='#{eurostaff_team_path}']"

      reset!
      euro_sign_in users(:admin_user)
      get eurostaff_root_path
      assert_select "[data-euro-side] a[href^='/admin/euro']"
    end

    test "with two roles the highest opens and the person switches to another of their own, never to someone else's" do
      also_final = euro_final_to(users(:player_two))
      euro_sign_in users(:player_two)

      get eurostaff_root_path
      assert_select "[data-euro-role]", text: "Country Host TO"
      assert_select "form[data-euro-acting] option", count: 2

      patch eurostaff_acting_path, params: { role_id: @spain.id }
      assert_redirected_to eurostaff_root_path
      follow_redirect!
      assert_select "[data-euro-role]", text: "Country TO · Spain"

      patch eurostaff_acting_path, params: { role_id: @catalunya.id }
      follow_redirect!
      assert_select "[data-euro-role]", text: "Country Host TO"
      assert_predicate also_final, :persisted?
    end

    test "one role: no switch is shown" do
      euro_sign_in users(:player_one)
      get eurostaff_root_path

      assert_select "form[data-euro-acting]", count: 0
    end
  end
end
