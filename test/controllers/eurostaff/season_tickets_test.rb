# frozen_string_literal: true

require "test_helper"

module Eurostaff
  # Owner on staging, 2026-12-11: the season's total of tickets is set on the Tickets page itself, with a chart of
  # how many each country has, its part of the total, and how many are still to give.
  class SeasonTicketsTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      euro_seats(200)
      euro_pool("ES", 50)
      euro_pool("PT", 30)
    end

    def total(tickets) = patch(eurostaff_ticket_total_path, params: { season: { tickets: tickets } })

    test "a site admin sets the season's total on the Tickets page" do
      euro_sign_in users(:admin_user)
      get eurostaff_tickets_path
      assert_select "form[data-euro-season-total] input[name='season[tickets]'][value='200']"

      assert_difference -> { AuditEvent.where(action: "euro_page_changed").count }, 1 do
        total(400)
      end
      assert_redirected_to eurostaff_tickets_path
      assert_equal 400, Euro::Championship.current.seats
      follow_redirect!
      assert_select "[data-euro-figure='free'] b", text: /320/
    end

    test "the chart shows each country's tickets and part of the total, largest first, and what is left" do
      euro_sign_in users(:admin_user)
      get eurostaff_tickets_path

      assert_select "[data-euro-chart] [data-euro-chart-row]", count: 2
      assert_select "[data-euro-chart] [data-euro-chart-row]:first-of-type[data-country='ES']"
      assert_select "[data-euro-chart-row][data-country='ES'] [data-part]", text: "25%"
      assert_select "[data-euro-chart-row][data-country='PT'] [data-part]", text: "15%"
      assert_select "[data-euro-chart-row][data-country='PT'] [data-tickets]", text: "30"
      assert_select "[data-euro-chart-left] [data-tickets]", text: "120"
      assert_select "[data-euro-chart-left] [data-part]", text: "60%"
      assert_select "[data-euro-chart-bar] i[data-country='ES'][style*='25.0%']"
    end

    test "a total under what the countries already have is refused with the number" do
      euro_sign_in users(:admin_user)
      total(79)
      assert_match(/80/, flash[:alert])
      assert_equal 200, Euro::Championship.current.seats

      total("")
      assert_predicate flash[:alert], :present?
      total(-5)
      assert_equal 200, Euro::Championship.current.seats
    end

    test "the Country Host TO changes the total only with the switch on; other TOs never" do
      euro_sign_in users(:player_one)
      get eurostaff_tickets_path
      assert_select "form[data-euro-season-total]", count: 0
      assert_select "[data-euro-season-locked]"
      assert_select "[data-euro-chart]"
      total(400)
      assert_response :not_found
      assert_equal 200, Euro::Championship.current.seats

      Euro::Permissions.set!(:final_to_changes_seats, true)
      get eurostaff_tickets_path
      assert_select "form[data-euro-season-total]"
      total(400)
      assert_equal 400, Euro::Championship.current.seats

      delete session_path
      euro_sign_in users(:player_two)
      get eurostaff_tickets_path
      assert_select "[data-euro-season]", count: 0
      total(900)
      assert_response :not_found
      assert_equal 400, Euro::Championship.current.seats
    end

    test "with no total yet the chart says so and nothing divides by zero" do
      Euro::CountryPool.delete_all
      euro_seats(0)
      euro_sign_in users(:admin_user)
      get eurostaff_tickets_path
      assert_response :success
      assert_select "[data-euro-chart-empty]"
      assert_select "[data-euro-chart-row]", count: 0
    end
  end
end
