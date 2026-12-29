# frozen_string_literal: true

require "test_helper"

module Organizer
  # The roster desk view: counters, flat chips and a hidden stats row per player.
  class RosterDeskTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @tournament.update!(price: 10, currency: "euro")
      @tournament.rounds.create!(type: SwissRound, number: 1)
      @tournament.event_participants.first.update!(checked_in: true, paid: true)
      @tournament.event_participants.first.update_columns(decklist: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations
      post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                              password: "password123" } }
    end

    test "a free event shows nothing about payment" do
      @tournament.update!(price: 0)

      get organizer_tournament_event_participants_path(@tournament, layout: "application")

      assert_response :success
      assert_select "#roster_count_unpaid", 0
      assert_select "form[action$='/mark_paid'], form[action$='/mark_unpaid']", 0
      assert_select "tbody", text: /Unpaid|Paid/, count: 0
    end

    test "an event paid at the venue keeps the payment marks without a price" do
      patch organizer_tournament_path(@tournament), params: { tournament: { price: "", payment_on_site: "1" } }

      assert_predicate @tournament.reload, :payment_on_site

      get organizer_tournament_event_participants_path(@tournament, layout: "application")

      assert_select "#roster_count_unpaid", 1
    end

    test "a row action comes back to the same place: the page morphs and keeps its scroll" do
      get organizer_tournament_event_participants_path(@tournament, layout: "application")

      assert_select "meta[name='turbo-refresh-method'][content=morph]"
      assert_select "meta[name='turbo-refresh-scroll'][content=preserve]"
      assert_select "form[action$='/check_in'] button[data-turbo-action=replace]", minimum: 1
    end

    test "each player has desk chips and a hidden stats row opened from its menu" do
      get organizer_tournament_event_participants_path(@tournament, layout: "application")

      assert_response :success
      assert_select "[data-controller~=row-expander]"
      assert_select "#roster_count_unpaid", "3"
      assert_select "tbody tr[id^=event_participant_]", 4
      assert_select "tbody tr[id^=stats_event_participant_][hidden]", 4
      assert_select "button[data-action='row-expander#toggle'][aria-expanded=false]", 4
      # On the computer's column and under the name on a phone.
      assert_select "tbody .desk-word", { text: "Checked in", count: 2 }
      assert_select "tbody .desk-word", { text: "Not checked in", count: 6 }
      assert_select "tbody span[role=img][aria-label]", minimum: 4
      assert_select "tbody td span", text: /\A\s*Decklist\s*\z/, count: 1
      assert_select "tbody td span", text: /\A\s*No decklist\s*\z/, count: 3
      assert_select "tbody th [data-row-phone]", { count: 4 }, "phones read the chips under the name"
      assert_select "#roster_count_no_decklist", "3"
    end

    # What was missing turns into a green word, instead of leaving the row.
    test "checked in, paid and a decklist each stay on the row as a green word" do
      player = @tournament.event_participants.first
      player.update_columns(checked_in_at: Time.current, paid: true, # rubocop:disable Rails/SkipsModelValidations
                            decklist: "https://moxfield.com/decks/abc")

      get organizer_tournament_event_participants_path(@tournament, layout: "application")

      ["Checked in", "Paid", "Decklist"].each do |word|
        assert_select "##{ActionView::RecordIdentifier.dom_id(player)} [data-tone=done]", { text: word, count: 2 }, word
      end
      assert_select "##{ActionView::RecordIdentifier.dom_id(player)} [data-tone=missing]", 0
    end

    test "a waitlisted player is listed with their waitlist position, not a rank" do
      waiting = @tournament.event_participants.create!(player_name: "Espera Um", accepted_terms: true,
                                                       player_email: "espera-#{SecureRandom.hex(3)}@example.com")
      waiting.update_columns(waitlisted: true, waitlist_position: 1) # rubocop:disable Rails/SkipsModelValidations

      get organizer_tournament_event_participants_path(@tournament)

      assert_response :success
      ranks = css_select("tbody tr[id^=event_participant_] th:first-child").map { |th| th.text.strip }
      assert_equal %w[1 2 3 4], ranks.first(4)
      assert_select "##{ActionView::RecordIdentifier.dom_id(waiting)} th:first-child", text: "Waitlist #1"

      get organizer_tournament_event_participants_path(@tournament, layout: "application")

      assert_select "tbody tr[id^=event_participant_]", 4, "the waitlist leaves the roster table"
      assert_select "[data-waitlist] [data-waitlist-row='#{waiting.id}']" do
        assert_select "td:first-child", text: "1"
        assert_select "th", text: /Espera Um/
        assert_select "form[action=?]", promote_organizer_tournament_event_participant_path(@tournament, waiting),
                      { count: 1 }, "Add to bracket until round 2 is out (late players)"
        assert_select "form[action=?] button", drop_organizer_tournament_event_participant_path(@tournament, waiting),
                      text: /Remove/
      end

      get organizer_tournament_event_participants_path(@tournament, layout: "application", status: "waitlisted")

      assert_select "tbody tr[id^=event_participant_]", 0
      assert_select "[data-waitlist] [data-waitlist-row]", 1
      assert_select "#roster_count_waitlisted", "1"
    end
  end
end
