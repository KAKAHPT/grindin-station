# frozen_string_literal: true

require "test_helper"

module Eurostaff
  class TicketsControllerTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      @algarve = euro_regional_to(users(:player_five), parent: @portugal, region: "Algarve")
      euro_seats(100)
      euro_pool("ES", 30)
    end

    test "the Final TO sees every country and sets its tickets" do
      euro_sign_in users(:player_one)
      get eurostaff_tickets_path

      assert_select "[data-euro-figure='free'] b", text: /70/
      assert_select "tr[data-euro-pool='ES'] input[name='pool[tickets]'][value='30']"
      assert_select "tr[data-euro-pool='ES'] [data-euro-pool-left]", text: (30 - Euro::Ledger.new.committed("ES")).to_s
      assert_select "tr[data-euro-pool='PT'] input[name='pool[tickets]'][value='0']"
      patch eurostaff_ticket_pool_path, params: { pool: { country: "PT", tickets: 20 } }
      assert_redirected_to eurostaff_tickets_path
      assert_equal 20, Euro::Ledger.new.pool("PT")

      patch eurostaff_ticket_pool_path, params: { pool: { country: "PT", tickets: 71 } }
      assert_match(/70/, flash[:alert])
      assert_equal 20, Euro::Ledger.new.pool("PT")
    end

    # Owner, 2026-12-11: a country without a TO said so and gave no way to name one.
    test "the Country Host TO gives a country TO from the line of a country that has none" do
      euro_pool("FR", 5)
      euro_sign_in users(:player_one)
      get eurostaff_tickets_path

      assert_select "tr[data-euro-pool='FR'] a[data-org-add='country_to'][href=?]",
                    eurostaff_team_path(member: { role: "country_to", country: "FR" })
      assert_select "tr[data-euro-pool='ES'] a[data-org-add]", count: 0

      Euro::Permissions.set!(:final_to_manages_roles, false)
      get eurostaff_tickets_path
      assert_select "a[data-org-add]", count: 0
    end

    test "the Final TO has the tickets by country TO too, and gives more to one picked from the list" do
      euro_sign_in users(:player_one)
      get eurostaff_tickets_path
      assert_select "[data-euro-ticket-views] a[aria-current='page']", text: "By country"
      assert_select "[data-euro-give-to]", count: 0

      get eurostaff_tickets_path(by: "to")
      assert_select "[data-euro-ticket-views] a[aria-current='page']", text: "By country TO"
      assert_select "tr[data-euro-pool]", count: 2
      assert_select "tr[data-euro-pool='ES'] td:first-child", text: /#{@spain.user.name}/
      assert_select "[data-euro-give-to] select[name='pool[country]'] option", count: 2
      assert_select "[data-euro-give-to] option[value='PT']", text: /#{@portugal.user.name}.*Portugal/
      assert_select "[data-euro-new-pool]", count: 0

      patch eurostaff_ticket_pool_path, params: { by: "to", pool: { country: "ES", add: 5 } }
      assert_redirected_to eurostaff_tickets_path(by: "to")
      assert_equal 35, Euro::Ledger.new.pool("ES")
      assert_equal 1, Notification.where(user: @spain.user, kind: "euro_pool_set").count

      patch eurostaff_ticket_pool_path, params: { by: "to", pool: { country: "ES", add: 66 } }
      assert_match(/100/, flash[:alert])
      patch eurostaff_ticket_pool_path, params: { by: "to", pool: { country: "ES", add: 0 } }
      assert flash[:alert].present?
      assert_equal 35, Euro::Ledger.new.pool("ES")
    end

    test "a country TO shares their pool among their own regional TOs only" do
      euro_sign_in users(:player_two)
      get eurostaff_tickets_path

      assert_select "[data-euro-figure='pool'] b", text: /30/
      assert_select "tr[data-euro-share='#{@catalunya.id}']"
      assert_select "tr[data-euro-share='#{@algarve.id}']", count: 0
      assert_select "tr[data-euro-pool]", count: 0
      patch eurostaff_ticket_share_path(@catalunya), params: { share: { tickets: 12 } }
      assert_equal 12, @catalunya.reload.tickets
      patch eurostaff_ticket_share_path(@catalunya), params: { share: { tickets: 31 } }
      assert_match(/30/, flash[:alert])

      patch eurostaff_ticket_share_path(@algarve), params: { share: { tickets: 1 } }
      assert_response :not_found
      patch eurostaff_ticket_pool_path, params: { pool: { country: "ES", tickets: 99 } }
      assert_response :not_found
      assert_equal 30, Euro::Ledger.new.pool("ES")
    end

    test "a regional TO sees their own tickets and changes none" do
      @catalunya.update!(tickets: 8)
      euro_accepted(@catalunya, tickets: 3)
      euro_sign_in users(:player_three)
      get eurostaff_tickets_path

      assert_select "[data-euro-figure='share'] b", text: /8/
      assert_select "[data-euro-figure='room'] b", text: /5/
      assert_select "form", count: 0, text: /Save/
      patch eurostaff_ticket_share_path(@catalunya), params: { share: { tickets: 50 } }
      assert_response :not_found
    end
  end
end
