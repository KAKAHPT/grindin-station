# frozen_string_literal: true

require "test_helper"

module Eurostaff
  class QualifiedControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include EuroTickets

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(100)
      euro_pool("ES", 30)
      euro_pool("PT", 10)
      @catalunya.update!(tickets: 10)
      @entry = euro_finished(@catalunya, tickets: 3)
      @placed = euro_placed(@entry)
    end

    test "the overview counts the tickets paid, not paid and to approve, each opening its list" do
      paid = euro_qualified(@entry, :player_three, place: 1)
      euro_qualified(@entry, :player_three, place: 2)
      euro_give(@entry, :player_three, @placed[2])
      Euro::Tickets::MarkPaid.call(by: euro_access(users(:player_one)), ticket: paid)
      euro_sign_in users(:player_one)
      get eurostaff_root_path

      assert_select "[data-euro-money] a[data-paid][href='#{eurostaff_qualified_path(paid: 'yes')}'] b", text: "1"
      assert_select "[data-euro-money] a[data-unpaid][href='#{eurostaff_qualified_path(paid: 'no')}'] b", text: "1"
      assert_select "[data-euro-money] a[data-to-approve] b", text: "1"

      get eurostaff_qualified_path(paid: "yes")
      assert_select "[data-euro-qualified] tr[data-euro-ticket]", count: 1
      assert_select "[data-euro-qualified] tr[data-euro-ticket='#{paid.id}']"
    end

    test "the Final TO approves a given ticket and marks it paid, then undoes it" do
      ticket = euro_give(@entry, :player_three, @placed[0]).first
      euro_sign_in users(:player_one)
      get eurostaff_qualified_path
      assert_select "[data-euro-to-approve] [data-euro-ticket='#{ticket.id}'] form[data-step='approve']"

      patch eurostaff_qualified_step_path(ticket, step: "approve")
      assert_redirected_to eurostaff_qualified_path
      assert ticket.reload.approved?
      follow_redirect!
      assert_select "[data-euro-qualified] tr[data-euro-ticket='#{ticket.id}'] [data-euro-paid='false']"
      assert_select "tr[data-euro-ticket-acts='#{ticket.id}'] form[data-step='paid']"

      patch eurostaff_qualified_step_path(ticket, step: "paid")
      assert ticket.reload.paid?
      patch eurostaff_qualified_step_path(ticket, step: "unpaid")
      assert_not ticket.reload.paid?
    end

    test "sending a ticket back needs a reason" do
      ticket = euro_give(@entry, :player_three, @placed[0]).first
      euro_sign_in users(:player_one)
      patch eurostaff_qualified_step_path(ticket, step: "send_back"), params: { ticket: { note: "no" } }
      assert_equal I18n.t("euro.refused.reason_required"), flash[:alert]
      patch eurostaff_qualified_step_path(ticket, step: "send_back"),
            params: { ticket: { note: "This player was disqualified" } }
      assert_equal "sent_back", ticket.reload.state
    end

    test "a TO sees their chain's tickets with the payment but cannot approve or mark paid" do
      ticket = euro_qualified(@entry, :player_three)
      euro_sign_in users(:player_three)
      get eurostaff_qualified_path
      assert_select "tr[data-euro-ticket='#{ticket.id}'] [data-euro-paid]"
      assert_select "form[data-step='paid']", count: 0
      assert_select "tr[data-euro-ticket-acts='#{ticket.id}'] form[data-euro-change-form]"
      patch eurostaff_qualified_step_path(ticket, step: "paid")
      assert_equal I18n.t("euro.refused.not_allowed"), flash[:alert]
      assert_not ticket.reload.paid?

      euro_sign_in users(:player_two)
      get eurostaff_qualified_path
      assert_select "tr[data-euro-ticket='#{ticket.id}']"
      assert_select "form[data-euro-change-form]", count: 0
    end

    test "another country's TO sees none of it and reaches none of it" do
      ticket = euro_qualified(@entry, :player_three)
      euro_sign_in users(:player_four)
      get eurostaff_qualified_path
      assert_select "tr[data-euro-ticket]", count: 0
      patch eurostaff_qualified_step_path(ticket, step: "paid")
      assert_response :not_found
      post eurostaff_qualified_change_path(ticket),
           params: { change: { kind: "release", participant_id: "", note: "Not mine to touch, really" } }
      assert_response :not_found
    end

    test "search by name and the not paid filter" do
      first = euro_qualified(@entry, :player_three, place: 1)
      second = euro_qualified(@entry, :player_three, place: 2)
      Euro::Tickets::MarkPaid.call(by: euro_access(users(:player_one)), ticket: first)
      euro_sign_in users(:player_one)
      get eurostaff_qualified_path, params: { paid: "no" }
      assert_select "tr[data-euro-ticket='#{second.id}']"
      assert_select "tr[data-euro-ticket='#{first.id}']", count: 0
      get eurostaff_qualified_path, params: { q: first.name }
      assert_select "tr[data-euro-ticket='#{first.id}']"
      get eurostaff_qualified_path, params: { q: "100%_nobody" }
      assert_select "tr[data-euro-ticket]", count: 0
    end

    test "a replacement climbs the chain and the Final TO accepts it" do
      ticket = euro_qualified(@entry, :player_three)
      euro_sign_in users(:player_three)
      post eurostaff_qualified_change_path(ticket),
           params: { change: { kind: "replace", participant_id: @placed[3].id, note: "Cannot travel that weekend" } }
      assert_redirected_to eurostaff_qualified_path
      change = Euro::TicketChange.sole
      follow_redirect!
      assert_select "[data-euro-change='#{change.id}'] form[data-step='withdraw']"
      assert_select "tr[data-euro-ticket-acts='#{ticket.id}'] [data-euro-frozen]"

      euro_sign_in users(:player_two)
      get eurostaff_qualified_path
      assert_select "[data-euro-changes-waiting] [data-euro-change='#{change.id}'] form[data-step='send_on']"
      patch eurostaff_change_step_path(change, step: "send_on"), params: { change: { note: "" } }
      assert_equal "with_final", change.reload.state

      euro_sign_in users(:player_one)
      get eurostaff_qualified_path
      assert_select "[data-euro-changes-waiting] [data-euro-change='#{change.id}'] form[data-step='accept']"
      patch eurostaff_qualified_step_path(ticket, step: "paid")
      assert_equal I18n.t("euro.refused.change_open"), flash[:alert]
      patch eurostaff_change_step_path(change, step: "accept"), params: { change: { note: "" } }
      assert_equal "accepted", change.reload.state
      assert_equal "replaced", ticket.reload.state
      assert_equal @placed[3].player_id, change.new_ticket.player_id
    end

    test "an unknown step is not found" do
      ticket = euro_qualified(@entry, :player_three)
      euro_sign_in users(:player_one)
      patch eurostaff_qualified_step_path(ticket, step: "destroy")
      assert_response :not_found
      patch eurostaff_change_step_path(ticket, step: "accept")
      assert_response :not_found
    end

    test "the overview counts the qualified players and lists what waits" do
      euro_give(@entry, :player_three, @placed[0])
      euro_qualified(@entry, :player_three, place: 2)
      euro_sign_in users(:player_one)
      get eurostaff_root_path
      assert_response :success
      assert_select "a[href='#{eurostaff_qualified_path}']", minimum: 1
      assert_includes response.body, I18n.t("eurostaff.waiting.to_approve_mine", count: 1)
      assert_includes response.body, I18n.t("eurostaff.waiting.not_paid_mine", count: 1)

      euro_sign_in users(:player_three)
      get eurostaff_root_path
      assert_includes response.body, I18n.t("eurostaff.waiting.to_give_mine", count: 1)
    end
  end
end
