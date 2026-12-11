# frozen_string_literal: true

require "test_helper"
require "csv"

module Eurostaff
  # Owner, 2026-12-11: export the qualified players and the tickets as CSV, each TO within their own reach.
  class ExportsControllerTest < ActionDispatch::IntegrationTest
    include EuroTickets

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(100)
      euro_pool("ES", 30)
      euro_pool("PT", 10)
      @madrid = euro_finished(@spain, tickets: 2)
      @porto = euro_finished(@portugal, tickets: 3)
      @approved = euro_qualified(@madrid, :player_two, place: 1)
      @given = euro_give(@madrid, :player_two, euro_placed(@madrid)[1]).first
      @other = euro_qualified(@porto, :player_four, place: 1)
    end

    def rows = CSV.parse(response.body.delete_prefix("﻿"), headers: true)

    test "the qualified export lists every live ticket in reach, with its state" do
      euro_sign_in users(:player_one)
      assert_difference -> { AuditEvent.where(action: "data_exported").count }, 1 do
        get eurostaff_qualified_export_path(format: :csv)
      end

      assert_response :success
      assert_equal "text/csv; charset=utf-8", response.headers["Content-Type"]
      assert_match(/euro-qualified-\d{4}-\d{2}-\d{2}\.csv/, response.headers["Content-Disposition"])
      assert_equal %w[player handle country event place given_by state approved_on paid_on], rows.headers
      assert_equal 3, rows.size
      mine = rows.find { |row| row["player"] == @approved.player.name }
      assert_equal ["ES", @madrid.event.name, "1", users(:player_two).name, "approved"],
                   mine.values_at("country", "event", "place", "given_by", "state")
      assert_predicate mine["approved_on"], :present?
      assert_nil mine["paid_on"]
      assert_equal "to_approve", rows.find { |row| row["player"] == @given.player.name }["state"]
      assert_not_includes response.body, "@example"
    end

    test "a paid ticket carries its date; a released one is left out" do
      Euro::Tickets::MarkPaid.call(by: euro_access(users(:player_one)), ticket: @approved)
      @other.update_columns(state: "released") # rubocop:disable Rails/SkipsModelValidations
      euro_sign_in users(:player_one)
      get eurostaff_qualified_export_path(format: :csv)

      assert_equal 2, rows.size
      assert_equal Date.current.iso8601, rows.find { |row| row["player"] == @approved.player.name }["paid_on"]
    end

    test "a country TO exports only their own chain" do
      euro_sign_in users(:player_two)
      get eurostaff_qualified_export_path(format: :csv)
      assert_equal [@madrid.event.name], rows.pluck("event").uniq

      get eurostaff_tickets_export_path(format: :csv)
      assert_equal [@madrid.event.name], rows.pluck("event")
    end

    test "the tickets export has one line per circuit event with its counts" do
      euro_sign_in users(:player_one)
      assert_difference -> { AuditEvent.where(action: "data_exported").count }, 1 do
        get eurostaff_tickets_export_path(format: :csv)
      end

      assert_equal %w[country to role event date state tickets given approved paid to_give], rows.headers
      assert_equal 2, rows.size
      madrid = rows.find { |row| row["event"] == @madrid.event.name }
      assert_equal ["ES", users(:player_two).name, "accepted", "2", "2", "1", "0", "0"],
                   madrid.values_at("country", "to", "state", "tickets", "given", "approved", "paid", "to_give")
      porto = rows.find { |row| row["event"] == @porto.event.name }
      assert_equal %w[3 1 1 0 2], porto.values_at("tickets", "given", "approved", "paid", "to_give")
    end

    test "a name that a spreadsheet would run as a formula is made safe" do
      @approved.player.user.update_columns(name: "=HYPERLINK(1)") # rubocop:disable Rails/SkipsModelValidations
      euro_sign_in users(:player_one)
      get eurostaff_qualified_export_path(format: :csv)
      assert_includes rows.pluck("player"), "'=HYPERLINK(1)"
    end

    test "nobody outside the staff downloads anything; the pages show the buttons" do
      get eurostaff_qualified_export_path(format: :csv)
      assert_redirected_to new_session_path

      euro_sign_in users(:player_six)
      get eurostaff_qualified_export_path(format: :csv)
      assert_response :not_found
      get eurostaff_tickets_export_path(format: :csv)
      assert_response :not_found

      delete session_path
      euro_sign_in users(:player_two)
      get eurostaff_qualified_path
      assert_select "a[data-euro-export][href=?]", eurostaff_qualified_export_path(format: :csv)
      get eurostaff_tickets_path
      assert_select "a[data-euro-export][href=?]", eurostaff_tickets_export_path(format: :csv)
    end
  end
end
