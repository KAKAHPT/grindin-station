# frozen_string_literal: true

require "test_helper"

module Euro
  module Roles
    class GiveTest < ActiveSupport::TestCase
      include EuroStaff

      test "giving a role audits it and tells the person" do
        organizer = euro_organizer(users(:player_two))

        role = Give.call(by: users(:admin_user), user: users(:player_two), role: "country_to", country: "es")

        assert_equal ["ES", organizer, users(:admin_user)], [role.country, role.event_organizer, role.added_by]
        assert_equal "euro_role_given", AuditEvent.recent.first.action
        assert_equal ["euro_role_given"], users(:player_two).notifications.map(&:kind)
      end

      test "a refused role raises, audits nothing and tells nobody" do
        assert_no_difference -> { AuditEvent.count }, -> { Notification.count } do
          assert_raises(ActiveRecord::RecordInvalid) do
            Give.call(by: users(:admin_user), user: users(:player_five), role: "country_to", country: "FR")
          end
        end
      end

      test "removing keeps the row, audits and tells the person" do
        role = euro_country_to(users(:player_two))

        assert_equal true, Remove.call(by: users(:admin_user), role: role)
        assert_not_nil role.reload.removed_at
        assert_equal "euro_role_removed", AuditEvent.recent.first.action
        assert_equal ["euro_role_removed"], users(:player_two).notifications.map(&:kind)
      end

      test "a country TO with regional TOs is not removed before them" do
        spain = euro_country_to(users(:player_two))
        euro_regional_to(users(:player_three), parent: spain)

        assert_equal :has_regionals, Remove.call(by: users(:admin_user), role: spain)
        assert_nil spain.reload.removed_at
      end
    end
  end
end
