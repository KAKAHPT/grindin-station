# frozen_string_literal: true

require "test_helper"

module Eurostaff
  class TicketRequestsControllerTest < ActionDispatch::IntegrationTest
    include EuroTickets

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(100)
      euro_pool("ES", 30)
      @catalunya.update!(tickets: 10)
      @entry = euro_accepted(@catalunya, tickets: 4)
    end

    test "a regional TO asks for more tickets, the country TO sends it on, the Final TO gives them" do
      euro_sign_in users(:player_three)
      get eurostaff_events_path
      assert_select "tr[data-euro-entry-acts='#{@entry.id}'] form[data-euro-more-form]"

      post eurostaff_event_more_path(@entry), params: { more: { amount: 3, note: "Sixty players signed up already" } }
      assert_redirected_to eurostaff_events_path
      asked = Euro::TicketRequest.sole
      follow_redirect!
      assert_select "[data-euro-more='#{asked.id}'] form[data-step='withdraw']"
      assert_select "tr[data-euro-entry-acts='#{@entry.id}'] [data-euro-more-open]"
      assert_select "tr[data-euro-entry-acts='#{@entry.id}'] form[data-euro-more-form]", count: 0

      euro_sign_in users(:player_two)
      get eurostaff_events_path
      assert_select "[data-euro-more='#{asked.id}'] form[data-step='grant']"
      assert_select "[data-euro-more='#{asked.id}'] form[data-step='forward']"
      patch eurostaff_more_step_path(asked, step: "forward")
      assert_equal "with_final", asked.reload.state

      euro_sign_in users(:player_one)
      get eurostaff_events_path
      assert_select "[data-euro-more='#{asked.id}'] form[data-step='forward']", count: 0
      patch eurostaff_more_step_path(asked, step: "grant"), params: { more: { amount: 2, note: "Two is what fits" } }
      assert_redirected_to eurostaff_events_path
      assert_equal %w[granted 2], [asked.reload.state, asked.amount.to_s]
      assert_equal 6, @entry.reload.tickets
    end

    test "a refusal comes back as an alert and changes nothing" do
      euro_sign_in users(:player_three)
      post eurostaff_event_more_path(@entry), params: { more: { amount: 3, note: "short" } }
      assert_redirected_to eurostaff_events_path
      assert_equal I18n.t("euro.refused.reason_required"), flash[:alert]
      assert_equal 0, Euro::TicketRequest.count
    end

    test "nobody outside the chain reaches an event or a request" do
      asked = Euro::TicketRequests::Ask.call(by: euro_access(users(:player_three)), euro_event: @entry, amount: 2,
                                             note: "Sixty players signed up already")
      euro_sign_in users(:player_four)
      post eurostaff_event_more_path(@entry), params: { more: { amount: 1, note: "Not my event at all, really" } }
      assert_response :not_found
      patch eurostaff_more_step_path(asked, step: "grant"), params: { more: { amount: 2 } }
      assert_response :not_found
      patch eurostaff_more_step_path(asked, step: "decline"), params: { more: { note: "No reason at all here" } }
      assert_response :not_found
      assert_equal "with_country", asked.reload.state

      euro_sign_in users(:player_six)
      post eurostaff_event_more_path(@entry), params: { more: { amount: 1, note: "I have no role whatsoever" } }
      assert_response :not_found
    end

    test "an unknown step is not found and the asker cannot answer their own request" do
      asked = Euro::TicketRequests::Ask.call(by: euro_access(users(:player_three)), euro_event: @entry, amount: 2,
                                             note: "Sixty players signed up already")
      euro_sign_in users(:player_three)
      patch eurostaff_more_step_path(asked, step: "destroy")
      assert_response :not_found
      patch eurostaff_more_step_path(asked, step: "grant"), params: { more: { amount: 2 } }
      assert_equal I18n.t("euro.refused.not_allowed"), flash[:alert]
      assert_equal "with_country", asked.reload.state
    end
  end
end
