# frozen_string_literal: true

require "test_helper"

module Eurostaff
  class TeamControllerTest < ActionDispatch::IntegrationTest
    include EuroStaff

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      @algarve = euro_regional_to(users(:player_five), parent: @portugal, region: "Algarve")
      euro_organizer(users(:player_six))
    end

    def add(**answers)
      post eurostaff_team_members_path, params: { member: answers }
    end

    test "the Final TO sees everyone and adds a country TO" do
      euro_sign_in users(:player_one)
      get eurostaff_team_path

      assert_response :success
      assert_select "tr[data-role-id]", count: 5
      assert_select "form[data-euro-add-member]"

      assert_difference -> { Euro::Role.active.country_tos.count }, 1 do
        add(account: "player6@example.com", role: "country_to", country: "FR")
      end
      assert_redirected_to eurostaff_team_path
      assert_equal users(:player_one), Euro::Role.order(:created_at).last.added_by
    end

    test "an organizer picked from the list gets the role by their id, and the list shows no e-mail" do
      picked = users(:player_six)
      euro_sign_in users(:player_one)
      get eurostaff_team_path
      offered = css_select("form[data-euro-add-member] .pk").first["data-people-picker-items-value"]
      assert_includes JSON.parse(offered).pluck("id"), picked.event_organizer.id
      assert_no_match(/@example/, offered)

      add(account: "pla", account_id: picked.event_organizer.id, role: "country_to", country: "FR")
      assert_equal picked, Euro::Role.active.find_by!(country: "FR").user

      assert_no_difference -> { Euro::Role.count } do
        add(account: "pla", account_id: SecureRandom.uuid, role: "country_to", country: "IT")
      end
    end

    test "the Final TO adds a regional TO under a country TO, and never gives the Final role" do
      euro_sign_in users(:player_one)

      add(account: "@player-six", role: "regional_to", parent_id: @portugal.id, region: "Minho")
      added = Euro::Role.order(:created_at).last
      assert_equal ["regional_to", "PT", @portugal, "Minho"], [added.role, added.country, added.parent, added.region]

      assert_no_difference -> { Euro::Role.count } do
        add(account: "player7@example.com", role: "final_to")
      end
      assert_response :not_found
    end

    test "with its switch off the Final TO sees the team but adds and removes nobody" do
      Euro::Permissions.set!(:final_to_manages_roles, false)
      euro_sign_in users(:player_one)

      get eurostaff_team_path
      assert_select "tr[data-role-id]", count: 5
      assert_select "form[data-euro-add-member]", count: 0
      assert_select "tr[data-role-id] form", count: 0

      assert_no_difference -> { Euro::Role.active.count } do
        add(account: "player6@example.com", role: "country_to", country: "FR")
        assert_response :not_found
        delete eurostaff_team_member_path(@spain)
        assert_response :not_found
      end
    end

    test "a country TO sees only their regional TOs and adds one in their own country" do
      euro_sign_in users(:player_two)
      get eurostaff_team_path

      assert_select "tr[data-role-id]", count: 1
      assert_select "tr[data-role-id='#{@catalunya.id}']"

      add(account: "player6@example.com", role: "country_to", country: "PT", parent_id: @portugal.id, region: "Aragón")
      added = Euro::Role.order(:created_at).last
      assert_equal ["regional_to", "ES", @spain, "Aragón"], [added.role, added.country, added.parent, added.region]
    end

    test "with its switch off a country TO adds and removes nobody" do
      Euro::Permissions.set!(:country_tos_add_regionals, false)
      euro_sign_in users(:player_two)

      get eurostaff_team_path
      assert_select "form[data-euro-add-member]", count: 0

      assert_no_difference -> { Euro::Role.active.count } do
        add(account: "player6@example.com", region: "Aragón")
        assert_response :not_found
        delete eurostaff_team_member_path(@catalunya)
        assert_response :not_found
      end
    end

    test "a country TO removes their own regional TO, never another country's nor a country TO" do
      euro_sign_in users(:player_two)

      delete eurostaff_team_member_path(@algarve)
      assert_response :not_found
      delete eurostaff_team_member_path(@portugal)
      assert_response :not_found
      assert_nil @algarve.reload.removed_at

      delete eurostaff_team_member_path(@catalunya)
      assert_redirected_to eurostaff_team_path
      assert_not_nil @catalunya.reload.removed_at
    end
  end

  class TeamRefusalsTest < ActionDispatch::IntegrationTest
    include EuroStaff

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      @algarve = euro_regional_to(users(:player_five), parent: @portugal, region: "Algarve")
      euro_organizer(users(:player_six))
    end

    def add(**answers)
      post eurostaff_team_members_path, params: { member: answers }
    end

    test "a refused member says why: no such account, no organizer account, a country that has its TO" do
      euro_sign_in users(:player_one)

      assert_no_difference -> { Euro::Role.count } do
        add(account: "nobody@example.com", role: "country_to", country: "FR")
        assert_response :unprocessable_content
        assert_select "[data-role-errors]", text: /No account/

        add(account: "player7@example.com", role: "country_to", country: "FR")
        assert_select "[data-role-errors]", text: /not an organizer yet/

        add(account: "player6@example.com", role: "country_to", country: "ES")
        assert_select "[data-role-errors]", text: /already has a country TO/
      end
    end

    test "a country TO with regional TOs is not removed before them" do
      euro_sign_in users(:player_one)

      delete eurostaff_team_member_path(@spain)
      assert_redirected_to eurostaff_team_path
      assert_nil @spain.reload.removed_at
      assert_match(/regional/, flash[:alert])
    end

    test "a regional TO has no team page" do
      euro_sign_in users(:player_three)

      get eurostaff_team_path
      assert_response :not_found
      add(account: "player6@example.com", region: "x")
      assert_response :not_found
    end
  end
end
