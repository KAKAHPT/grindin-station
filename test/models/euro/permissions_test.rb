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

    # A page asks the same switch once per line (Eurostaff Tickets: Give country TO on every country), and a
    # repeated query the query cache did not catch failed CI with Prosopite (2026-12-18): one read per request.
    test "the switches are read once per request, and a switch set is read back at once" do
      assert_queries_count(1) do
        3.times { Permissions.on?(:tos_submit_events) }
        Permissions.on?(:final_to_edits_page)
      end

      Permissions.set!(:tos_submit_events, false)
      assert_not Permissions.on?(:tos_submit_events)
      assert_not Permissions.all[:tos_submit_events]
    end
  end
end
