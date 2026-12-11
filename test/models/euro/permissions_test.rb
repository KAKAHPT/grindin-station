# frozen_string_literal: true

require "test_helper"

module Euro
  class PermissionsTest < ActiveSupport::TestCase
    test "every switch starts on, except the Final TO changing the seats" do
      assert_equal %i[tos_submit_events country_tos_add_regionals tos_ask_tickets final_to_changes_seats
                      final_to_manages_roles final_to_publishes_news final_to_edits_page country_tos_write_news], Permissions::DEFAULTS.keys
      assert_equal [:final_to_changes_seats], Permissions.all.reject { |_key, on| on }.keys
    end

    test "a switch is stored and read back, an unknown one raises" do
      Permissions.set!(:final_to_edits_page, false)
      Permissions.set!("final_to_changes_seats", true)

      assert_not Permissions.on?(:final_to_edits_page)
      assert Permissions.on?(:final_to_changes_seats)
      assert_equal "false", SiteSetting.get("euro.final_to_edits_page")
      assert_raises(KeyError) { Permissions.on?(:import_events) }
      assert_raises(KeyError) { Permissions.set!(:import_events, true) }
    end
  end
end
