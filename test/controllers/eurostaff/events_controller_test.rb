# frozen_string_literal: true

require "test_helper"

module Eurostaff
  class EventsControllerTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    REASON = "The date clashes with another event."

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(100)
      euro_pool("ES", 30)
      @catalunya.update!(tickets: 10)
    end

    def submitted(role, user)
      Euro::Events::Submit.call(by: euro_access(users(user)), event: euro_tournament(role), tickets: 4,
                                note: "Our yearly open.")
    end

    def step(entry, name, **answers)
      patch eurostaff_event_step_path(entry, step: name), params: { entry: answers }
    end

    test "a TO submits one of their own tournaments from the Events page" do
      tournament = euro_tournament(@catalunya)
      euro_sign_in users(:player_three)
      get eurostaff_events_path

      assert_select "form[data-euro-submit] select option[value='#{tournament.id}']", text: /#{tournament.name}/
      post eurostaff_events_path, params: { entry: { event_id: tournament.id, tickets: 3, note: "First one." } }
      assert_redirected_to eurostaff_events_path
      entry = Euro::Event.find_by!(event: tournament)
      assert_equal ["with_country", 3], [entry.state, entry.tickets]

      follow_redirect!
      assert_select "[data-euro-entry='#{entry.id}'] [data-euro-state]", text: "With the country TO"
      assert_select "form[data-euro-submit] select option[value='#{tournament.id}']", count: 0
    end

    test "the country TO sends a regional TO's request on, and the Final TO accepts it" do
      entry = submitted(@catalunya, :player_three)
      euro_sign_in users(:player_two)
      get eurostaff_events_path

      assert_select "[data-euro-waiting] [data-euro-entry='#{entry.id}']" do
        assert_select "[data-euro-thread] p", text: /Our yearly open\./
        assert_select "form[data-step='send_on']"
        assert_select "form[data-step='send_back'] textarea[required][minlength='10']"
        assert_select "form[data-step='decline']", count: 0
      end
      step(entry, "send_on", tickets: 3)
      assert_equal "with_final", entry.reload.state

      euro_sign_in users(:player_one)
      get eurostaff_events_path
      assert_select "[data-euro-waiting] [data-euro-entry='#{entry.id}'] form[data-step='accept']"
      step(entry, "accept", note: "Welcome.")
      assert_equal ["accepted", 3], [entry.reload.state, entry.tickets]
      follow_redirect!
      assert_select "[data-euro-circuit] [data-euro-entry='#{entry.id}']"
    end

    test "a refusal says why, with the number, and changes nothing" do
      entry = submitted(@catalunya, :player_three)
      Euro::Events::SendOn.call(by: euro_access(users(:player_two)), euro_event: entry, tickets: 12)
      euro_sign_in users(:player_one)

      step(entry, "accept")
      assert_redirected_to eurostaff_events_path
      assert_match(/2 tickets/, flash[:alert])
      step(entry, "decline", note: "short")
      assert_match(/reason/i, flash[:alert])
      assert_equal "with_final", entry.reload.state
      step(entry, "decline", note: REASON)
      assert_equal "declined", entry.reload.state
    end

    test "nobody acts on, or reads, a request outside their chain" do
      entry = submitted(@catalunya, :player_three)
      euro_sign_in users(:player_four)

      get eurostaff_events_path
      assert_select "[data-euro-entry='#{entry.id}']", count: 0
      step(entry, "send_on")
      assert_response :not_found
      step(entry, "explode")
      assert_response :not_found
      assert_equal "with_country", entry.reload.state

      euro_sign_in users(:player_six)
      get eurostaff_events_path
      assert_response :not_found
    end

    test "another organizer's tournament is never submitted" do
      euro_sign_in users(:player_three)
      post eurostaff_events_path, params: { entry: { event_id: euro_tournament(@portugal).id, tickets: 2 } }

      assert_redirected_to eurostaff_events_path
      assert_predicate flash[:alert], :present?
      assert_equal 0, Euro::Event.count
    end

    test "a request sent back is answered or withdrawn by its submitter" do
      entry = submitted(@spain, :player_two)
      Euro::Events::SendBack.call(by: euro_access(users(:player_one)), euro_event: entry, note: REASON)
      euro_sign_in users(:player_two)
      get eurostaff_events_path

      assert_select "[data-euro-mine] [data-euro-entry='#{entry.id}']" do
        assert_select "[data-euro-thread] p", text: /#{REASON}/o
        assert_select "form[data-step='resubmit']"
        assert_select "form[data-step='withdraw']"
      end
      step(entry, "resubmit", tickets: 2, note: "Moved to the 14th.")
      assert_equal ["with_final", 2], [entry.reload.state, entry.tickets]
      step(entry, "withdraw")
      assert_equal "withdrawn", entry.reload.state
    end
  end

  class EventsSwitchAndOverviewTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    REASON = "The date clashes with another event."

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(100)
      euro_pool("ES", 30)
      @catalunya.update!(tickets: 10)
    end

    def submitted(role, user)
      Euro::Events::Submit.call(by: euro_access(users(user)), event: euro_tournament(role), tickets: 4,
                                note: "Our yearly open.")
    end

    def step(entry, name, **answers)
      patch eurostaff_event_step_path(entry, step: name), params: { entry: answers }
    end

    test "with the TOs' switch off the form is gone and the Final TO adds events for them" do
      Euro::Permissions.set!(:tos_submit_events, false)
      tournament = euro_tournament(@catalunya)
      euro_sign_in users(:player_three)
      get eurostaff_events_path
      assert_select "form[data-euro-submit]", count: 0

      euro_sign_in users(:player_one)
      get eurostaff_events_path
      assert_select "form[data-euro-add] select option[value='#{tournament.id}']"
      post eurostaff_events_path, params: { entry: { event_id: tournament.id, tickets: 4, for_to: "1" } }
      entry = Euro::Event.find_by!(event: tournament)
      assert_equal ["accepted", @catalunya], [entry.state, entry.role]
    end

    test "the Overview lists what waits, oldest first, and the menu counts it" do
      older = submitted(@spain, :player_two)
      older.update!(state_since: 3.days.ago)
      newer = submitted(@portugal, :player_four)
      euro_sign_in users(:player_one)
      get eurostaff_root_path

      assert_select "[data-euro-waiting-list] li", count: 2
      assert_select "[data-euro-waiting-list] li:first-child", text: /#{older.event.name}/
      assert_select "[data-euro-side] a[href='#{eurostaff_events_path}'] .eu-count", text: "2"
      assert_predicate newer.reload, :with_final?

      euro_sign_in users(:player_two)
      get eurostaff_root_path
      assert_select "[data-euro-waiting-list] li", count: 1
      assert_select "[data-euro-waiting-list] li", text: /Country Host TO/
      assert_select "[data-euro-side] a[href='#{eurostaff_events_path}'] .eu-count", count: 0
    end
  end
end
