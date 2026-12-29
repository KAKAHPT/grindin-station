# frozen_string_literal: true

require "test_helper"

module Organizer
  # The circuit final's review (2026-12-17): Invite N only while the final takes registrations, with a note that says
  # what to do in every other state; a co-organizer's "I can't go" notice opens a page they can open; linking a final
  # never fails on the final's own record; the final's choices are tournaments not started yet (and the current
  # final); a blocked account is never a seat.
  class CircuitFinalReviewTest < ActionDispatch::IntegrationTest
    setup do
      @organizer = event_organizers(:standard_organizer)
      @circuit = circuits(:standard_circuit)
      @final = tournament("The Final", :registration_open)
      @circuit.update!(ending: "final", final_event: @final, final_spots: 3)
      @players = %i[player_one player_two player_three player_four].map { |key| players(key) }
      @players.each_with_index do |player, index|
        CircuitStanding.create!(circuit: @circuit, player: player, points: 400 - (index * 100))
      end
      tournament("Played", :finished, circuit: @circuit)
    end

    def tournament(name, state, circuit: nil)
      event = Tournament.create!(name: name, event_organizer: @organizer, circuit: circuit, state: :registration_open,
                                 start_time: 30.days.from_now, end_time: 30.days.from_now + 8.hours)
      event.update_columns(state: Tournament.states.fetch(state.to_s)) # rubocop:disable Rails/SkipsModelValidations
      event
    end

    def to(state)
      @final.update_columns(state: Tournament.states.fetch(state)) # rubocop:disable Rails/SkipsModelValidations
    end

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    test "with the final's registration closed a free seat is added on its Roster tab, never by Invite" do
      to("registration_closed")
      sign_in users(:organizer_user)
      get organizer_circuit_path(@circuit)

      assert_select "[data-final-invite]", 0
      assert_select "[data-final-closed=closed] a[href=?]",
                    organizer_tournament_event_participants_path(@final, layout: "application")
    end

    test "a draft final asks to open its registration, a canceled one to choose another final" do
      sign_in users(:organizer_user)
      to("draft")
      get organizer_circuit_path(@circuit)
      assert_select "[data-final-invite]", 0
      assert_select "[data-final-closed=draft] a[href=?]", organizer_tournament_path(@final)

      to("canceled")
      get organizer_circuit_path(@circuit)
      assert_select "[data-final-invite]", 0
      assert_select "[data-final-closed=canceled] a[href=?]", edit_organizer_circuit_path(@circuit)
    end

    test "while the final takes registrations Invite N stays and no note shows" do
      sign_in users(:organizer_user)
      get organizer_circuit_path(@circuit)

      assert_select "[data-final-invite]", 1
      assert_select "[data-final-closed]", 0
    end

    test "a co-organizer's I can't go notice opens the final's Invitations, the owner's the Final section" do
      helper = User.create!(name: "Co Organizer", email_address: "co-#{SecureRandom.hex(4)}@example.com",
                            password: "password123", confirmed_at: Time.current)
      EventStaff.create!(event: @final, user: helper, role: "organizer")
      invited = @players.first.user
      invitation = @final.event_invitations.create!(user: invited, invited_by: users(:organizer_user))
      Invitations::Decline.call(invitation, by: invited)

      { helper => organizer_tournament_invitations_path(@final),
        users(:organizer_user) => organizer_circuit_path(@circuit, tab: "final",
                                                                   anchor: "circuit-final") }.each do |user, path|
        sign_in user
        get notifications_path
        link = css_select("a").find { |a| a.text.include?(invited.display_name) && a.text.include?(@final.name) }
        assert_equal path, link&.[]("href"), user.name
      end
    end

    test "linking a final whose own record would not validate still saves the circuit" do
      final = tournament("Odd Final", :registration_open)
      final.update_columns(name: "") # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)

      patch organizer_circuit_path(@circuit),
            params: { circuit: { ending: "final", final_event_id: final.id, final_spots: 3 } }

      assert_redirected_to organizer_circuit_path(@circuit, tab: "settings")
      assert_equal final.id, @circuit.reload.final_event_id
      assert_predicate final.reload, :invitation_only
    end

    test "the final's choices are tournaments not started yet, and always the current final" do
      waiting = tournament("Waiting", :registration_closed)
      running = tournament("Running", :swiss)
      past = tournament("Past", :finished)
      to("swiss")

      ids = Circuit.final_choices(@organizer, @circuit.reload).ids

      assert_includes ids, waiting.id
      assert_includes ids, @final.id
      assert_not_includes ids, running.id
      assert_not_includes ids, past.id
    end

    test "a blocked account is never a seat" do
      @players.first.user.update_columns(blocked_at: Time.current) # rubocop:disable Rails/SkipsModelValidations

      list = Circuits::FinalList.new(@circuit.reload)

      assert_equal [2, 3, 4], list.seats.map(&:place)
      assert_equal([[1, "no_account"]], list.out.map { |row| [row.place, row.state] })
    end
  end
end
