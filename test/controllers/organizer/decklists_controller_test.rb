# frozen_string_literal: true

require "test_helper"

module Organizer
  # Moxfield decks (2026-12-09): during the event the staff open the copy a player registered with.
  class DecklistsControllerTest < ActionDispatch::IntegrationTest
    include ActiveJob::TestHelper

    setup do
      @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
      ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                            state: :registration_open)
      @entry = @tournament.event_participants.first
      @entry.update_columns(deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 1.day.ago, # rubocop:disable Rails/SkipsModelValidations
                            decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg")
    end

    teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def new_user(name)
      User.create!(name: name, email_address: "#{name.downcase}-#{SecureRandom.hex(3)}@example.com",
                   password: "password123", confirmed_at: Time.current)
    end

    test "the event's staff see the registered copy grouped by type, with Moxfield as a second choice" do
      judge = new_user("Judge")
      EventStaff.create!(event: @tournament, user: judge, role: "judge")
      sign_in judge
      get organizer_tournament_decklist_path(@tournament, @entry)
      assert_response :success
      assert_select "[data-deck-list] [data-deck-group=Creature]", text: /Creatures/
      assert_select "[data-deck-list] [data-deck-group=Land]"
      assert_select "a[href='https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg'][target=_blank]"
    end

    test "a player of the event never sees the copy" do
      sign_in @entry.player.user
      get organizer_tournament_decklist_path(@tournament, @entry)
      assert_response :redirect
      assert_select "[data-deck-list]", count: 0
    end

    test "staff of another event never see the copy" do
      other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      judge = new_user("Other")
      EventStaff.create!(event: other, user: judge, role: "judge")
      sign_in judge
      get organizer_tournament_decklist_path(@tournament, @entry)
      assert_response :redirect
      get organizer_tournament_decklist_path(other, @entry)
      assert_response :not_found
    end

    test "the roster's Decklist opens the copy in the dialog" do
      sign_in users(:organizer_user)
      get organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_select "a[data-decklist-copy][data-turbo-frame=modal][href=?]",
                    organizer_tournament_decklist_path(@tournament, @entry)
    end

    # Owner, 2026-12-13: Add player asks for no deck (no decklist, no Commander / Partner); each player gives theirs
    # on the event's You card. The roster's own edit still takes a link (below).
    test "Add player has no deck fields and takes no deck" do
      sign_in users(:organizer_user)
      get new_organizer_tournament_event_participant_path(@tournament)
      assert_response :success
      assert_select "input[name='event_participant[decklist]']", count: 0
      assert_select "[data-commander-fields]", count: 0

      assert_no_enqueued_jobs only: Moxfield::ImportJob do
        post organizer_tournament_event_participants_path(@tournament),
             params: { mode: "manual", event_participant: { player_name: "Guest Deck", accepted_terms: "1",
                                                            decklist: "https://moxfield.com/decks/Guest123",
                                                            commanders: ["Tymna the Weaver"] } }
      end
      guest = @tournament.event_participants.joins(:player).find_by!(players: { guest_name: "Guest Deck" })
      assert_predicate guest.decklist, :blank?
      assert_empty guest.commanders.compact_blank
    end

    test "staff changing a player's link imports the new one" do
      sign_in users(:organizer_user)
      assert_enqueued_with(job: Moxfield::ImportJob, args: [@entry],
                           priority: Moxfield::ImportJob::PRIORITIES[:event]) do
        patch organizer_tournament_event_participant_path(@tournament, @entry),
              params: { event_participant: { decklist: "https://moxfield.com/decks/Changed9" } }
      end
    end
  end
end
