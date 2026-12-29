# frozen_string_literal: true

require "test_helper"

module Organizer
  # The organizer's circuit page on a phone: one page at a time behind the Menu button, the banner's actions in one
  # menu, the events as lines with a ⋯ menu. A computer keeps the whole page with its bar of shortcuts.
  # rubocop:disable-next Rails/SkipsModelValidations -- states and owners set straight on the rows
  class CircuitDeskPhoneTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @organizer = event_organizers(:standard_organizer)
      @circuit = circuits(:standard_circuit)
      @circuit.update!(event_organizer: @organizer)
      @circuit.events.update_all(circuit_id: nil)
      @finished = event("Played", start: 10.days.ago, state: "finished")
      @later = event("Later", start: 40.days.from_now, state: "registration_open")
      @sooner = event("Sooner", start: 20.days.from_now, state: "registration_open")
      owner = users(:organizer_user)
      post session_path, params: { session: { email_address: owner.email_address, password: "password123" } }
    end

    def event(name, start:, state:, organizer: @organizer)
      Tournament.create!(name: name, event_organizer: organizer, circuit: @circuit, state: :registration_open,
                         start_time: start, end_time: start + 8.hours)
        .tap { |made| made.update_columns(state: Tournament.states.fetch(state)) }
    end

    def other_organizer
      user = User.create!(name: "Other Organizer", email_address: "other-desk@example.com", password: "password123")
      user.initialize_organizer
      user.event_organizer
    end

    def open_on_a_phone = css_select("section.co-sec:not(.co-wide)").pluck("id")

    test "the page opens on Events and each line of the menu opens its own page" do
      get organizer_circuit_path(@circuit)

      assert_equal ["circuit-events"], open_on_a_phone
      assert_select ".lg-tabs.co-phone [data-tabs-drawer-here]", text: "Events"
      assert_select "nav.co-jump.co-wide a", 5
      lines = css_select(".lg-tabs .tabs-drawer-links a span:first-of-type").map { |line| line.text.strip }
      assert_equal %w[Requests Events Points Standings Settings], lines

      %w[requests points standings settings].each do |tab|
        get organizer_circuit_path(@circuit, tab: tab)
        assert_equal ["circuit-#{tab}"], open_on_a_phone
        assert_select ".tabs-drawer-links a.on[href=?]", organizer_circuit_path(@circuit, tab: tab), 1
      end
    end

    test "an unknown page and the final of a circuit without one open Events" do
      ["final", "nothing", { a: "b" }].each do |tab|
        get organizer_circuit_path(@circuit, tab: tab)
        assert_response :success
        assert_equal ["circuit-events"], open_on_a_phone
      end
    end

    test "a circuit that ends in a final has its page in the menu" do
      final = Tournament.create!(name: "Final", event_organizer: @organizer, state: :registration_open,
                                 start_time: 60.days.from_now, end_time: 61.days.from_now)
      @circuit.update!(ending: "final", final_event: final, final_spots: 4)

      get organizer_circuit_path(@circuit, tab: "final")
      assert_equal ["circuit-final"], open_on_a_phone
      assert_select ".tabs-drawer-links a", 6
    end

    test "the banner says the events, the players and the next day in one line, with one Actions menu" do
      get organizer_circuit_path(@circuit)

      day = I18n.l(@sooner.start_time.to_date, format: :short, locale: :en)
      assert_select ".co-phone[data-circuit-summary]", text: "3 events, 0 players. Next on #{day}."
      assert_select ".co-phone [data-hero-menu]" do
        assert_select "a[href=?]", new_organizer_tournament_path(circuit_id: @circuit.id), 1
        assert_select "a[href=?]", new_organizer_league_path(circuit_id: @circuit.id), 1
        assert_select "a[href=?]", circuit_path(@circuit), 1
        assert_select "details [data-addable-event]"
      end
    end

    test "events still to come are in order of day, then the finished ones from the latest, then the canceled" do
      older = event("Older", start: 30.days.ago, state: "finished")
      off = event("Off", start: 5.days.from_now, state: "canceled")

      get organizer_circuit_path(@circuit)
      assert_equal [@sooner, @later, @finished, older, off].map(&:id),
                   css_select("[data-circuit-row]").pluck("data-circuit-row")
      heads = css_select("[data-circuit-group]").map { |head| head.text.squish }
      assert_equal ["Upcoming 2", "Finished 2", "Canceled 1"], heads
    end

    test "the menu of a line opens the event, marks a split final and removes it" do
      get organizer_circuit_path(@circuit)

      assert_select "[data-circuit-row='#{@finished.id}']" do
        assert_select "a.ce-name[href=?]", organizer_tournament_path(@finished), text: "Played"
        assert_select "[role=menuitemcheckbox][aria-checked=false]", 1
        assert_select "form[action=?] [role=menuitem]", organizer_circuit_event_path(@circuit, @finished), 1
      end
      assert_select "[data-circuit-row='#{@sooner.id}'] [role=menuitemcheckbox]", 0, "only a finished event splits"

      patch split_organizer_circuit_path(@circuit), params: { event_id: @finished.id, split: "1" }
      follow_redirect!
      assert_equal ["circuit-events"], open_on_a_phone
      assert_select "[data-circuit-row='#{@finished.id}'] [role=menuitemcheckbox][aria-checked=true]", 1
    end

    test "another organizer's event says whose it is, opens its public page and can only be removed" do
      guest = event("Guest", start: 25.days.from_now, state: "registration_open")
      guest.update_columns(event_organizer_id: other_organizer.id)
      guest.reload

      get organizer_circuit_path(@circuit)
      assert_select "[data-circuit-row='#{guest.id}']", text: /by #{Regexp.escape(guest.event_organizer.name)}/ do
        assert_select "a.ce-name[href=?][target=_blank]", play_event_path(guest.slug)
        assert_select "form[action=?]", remove_event_organizer_circuit_path(@circuit, event_id: guest.id), 1
        assert_select "form", 1
      end
    end

    test "each action comes back to the page it was made on" do
      patch points_organizer_circuit_path(@circuit), params: { reset: "1" }
      assert_redirected_to organizer_circuit_path(@circuit, tab: "points")

      patch organizer_circuit_path(@circuit), params: { circuit: { name: "New name" } }
      assert_redirected_to organizer_circuit_path(@circuit, tab: "settings")

      delete organizer_circuit_event_path(@circuit, @later)
      assert_redirected_to organizer_circuit_path(@circuit)
    end

    test "refused points stay open with what was typed" do
      patch points_organizer_circuit_path(@circuit),
            params: { circuit: { points_rules: { mode: "by_size", participation: "-1",
                                                 tiers: [{ name: "", min_players: "x" }] } } }

      assert_response :unprocessable_content
      assert_equal ["circuit-points"], open_on_a_phone
      assert_select "#circuit-points [role=alert]", 1
    end

    test "requests waiting show beside the menu button, and an answer comes back to them" do
      get organizer_circuit_path(@circuit)
      assert_select "[data-circuit-waiting]", 0

      request = waiting_request
      get organizer_circuit_path(@circuit)
      assert_select "a[data-circuit-waiting][href=?]", organizer_circuit_path(@circuit, tab: "requests"),
                    text: "1 request"

      patch decline_organizer_circuit_request_path(request)
      assert_redirected_to organizer_circuit_path(@circuit, tab: "requests")
    end

    test "the notice of a request opens Requests" do
      request = waiting_request
      notice = Notification.create!(user: users(:organizer_user), kind: "circuit_request_received", subject: request)

      post open_notification_path(notice)
      assert_redirected_to organizer_circuit_path(@circuit, tab: "requests")
    end

    def waiting_request
      @circuit.update!(accepts_requests: true)
      asking = Tournament.create!(name: "Asking", event_organizer: other_organizer, state: :registration_open,
                                  start_time: 15.days.from_now, end_time: 16.days.from_now)
      CircuitRequest.create!(circuit: @circuit, event: asking, requested_by: asking.event_organizer.user)
    end

    test "Cancel on the form goes back to Settings; on a new circuit, to the list" do
      get edit_organizer_circuit_path(@circuit)
      assert_select "a[href='#{organizer_circuit_path(@circuit, tab: "settings")}']", text: "Cancel"
      get new_organizer_circuit_path
      assert_select "a[href='#{organizer_circuits_path}']", text: "Cancel"
    end
  end
end
