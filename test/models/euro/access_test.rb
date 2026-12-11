# frozen_string_literal: true

require "test_helper"

module Euro
  class AccessTest < ActiveSupport::TestCase
    include EuroStaff

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      @algarve = euro_regional_to(users(:player_five), parent: @portugal, region: "Algarve")
    end

    def access(user, **) = Access.new(user, **)

    test "who is staff and which role they act in" do
      assert_not access(nil).staff?
      assert_not access(users(:player_six)).staff?
      assert_nil access(users(:player_six)).role

      assert_predicate access(users(:player_one)), :final?
      assert_predicate access(users(:player_two)), :country_to?
      assert_predicate access(users(:player_three)), :regional_to?
      assert_equal @spain, access(users(:player_two)).role
    end

    test "a site admin without a role acts as the Final TO" do
      admin = access(users(:admin_user))

      assert_predicate admin, :staff?
      assert_predicate admin, :site_admin?
      assert_predicate admin, :final?
      assert_nil admin.role
    end

    test "with two roles the highest opens, and only one's own role can be picked" do
      also_final = euro_final_to(users(:player_two))

      assert_equal also_final, access(users(:player_two)).role
      assert_equal @spain, access(users(:player_two), acting_as: @spain.id).role
      assert_predicate access(users(:player_two), acting_as: @spain.id), :country_to?
      assert_equal also_final, access(users(:player_two), acting_as: @portugal.id).role
    end

    test "roles: the Final TO while its switch is on, a site admin always, nobody else" do
      assert access(users(:player_one)).can?(:manage_roles)
      assert_not access(users(:player_two)).can?(:manage_roles)
      assert_not access(users(:player_one)).can?(:give_final_role)
      assert access(users(:admin_user)).can?(:give_final_role)

      Permissions.set!(:final_to_manages_roles, false)

      assert_not access(users(:player_one)).can?(:manage_roles)
      assert access(users(:admin_user)).can?(:manage_roles)
    end

    test "regional TOs: their country TO while its switch is on, and whoever manages roles" do
      assert access(users(:player_two)).can?(:add_regional)
      assert access(users(:player_one)).can?(:add_regional)
      assert_not access(users(:player_three)).can?(:add_regional)

      Permissions.set!(:country_tos_add_regionals, false)

      assert_not access(users(:player_two)).can?(:add_regional)
      assert access(users(:player_one)).can?(:add_regional)
    end

    test "removing: a country TO only their own regional TOs, the Final TO never a Final TO" do
      spain = access(users(:player_two))
      assert spain.can?(:remove_role, @catalunya)
      assert_not spain.can?(:remove_role, @algarve)
      assert_not spain.can?(:remove_role, @portugal)
      assert_not spain.can?(:remove_role, @spain)

      final = access(users(:player_one))
      assert final.can?(:remove_role, @spain)
      assert final.can?(:remove_role, @algarve)
      assert_not final.can?(:remove_role, @final)
      assert access(users(:admin_user)).can?(:remove_role, @final)

      Permissions.set!(:final_to_manages_roles, false)
      assert_not final.can?(:remove_role, @spain)
      Permissions.set!(:country_tos_add_regionals, false)
      assert_not spain.can?(:remove_role, @catalunya)
    end

    test "the public page and the seats follow their switches, a site admin is never limited" do
      final = access(users(:player_one))
      admin = access(users(:admin_user))

      assert final.can?(:edit_page)
      assert_not final.can?(:change_seats)
      assert_not access(users(:player_two)).can?(:edit_page)
      assert admin.can?(:change_seats)

      Permissions.set!(:final_to_edits_page, false)
      Permissions.set!(:final_to_changes_seats, true)

      assert_not final.can?(:edit_page)
      assert final.can?(:change_seats)
      assert admin.can?(:edit_page)
    end

    test "Admin Euro is for site admins, and an unknown action raises" do
      assert access(users(:admin_user)).can?(:admin)
      assert_not access(users(:player_one)).can?(:admin)
      assert_raises(ArgumentError) { access(users(:player_one)).can?(:fly) }
    end
  end
end
