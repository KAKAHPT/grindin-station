# frozen_string_literal: true

require "test_helper"

module Organizer
  # Owner, 2026-12-06: organizers and judges open a player's decklist while the tournament runs, from the roster and
  # from the Judge Center's tables.
  class DecklistLinksTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @linked, @named, @unsafe, @empty = @round.pods.first.event_participants.to_a
      @linked.update!(decklist: "moxfield.com/decks/abc123")
      @named.update_columns(decklist: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations
      @unsafe.update_columns(decklist: "javascript:alert(1)") # rubocop:disable Rails/SkipsModelValidations
      @empty.update!(decklist: nil)
      judge = User.create!(name: "Judge", email_address: "judge-#{SecureRandom.hex(3)}@example.com",
                           password: "password123")
      EventStaff.create!(event: @tournament, user: judge, role: "judge")
      post session_path, params: { session: { email_address: judge.email_address, password: "password123" } }
    end

    test "a decklist address is a safe web link; anything else never is" do
      assert_equal "https://moxfield.com/decks/abc123", @linked.decklist_url
      assert_equal "http://example.com/d", EventParticipant.new(decklist: " http://example.com/d ").decklist_url
      assert_nil @named.decklist_url
      assert_nil @unsafe.decklist_url
      assert_nil @empty.decklist_url
    end

    test "the roster opens each decklist in a new tab" do
      get organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_response :success
      assert_select "a[data-decklist-link][href='https://moxfield.com/decks/abc123'][target=_blank][rel~=noopener]",
                    minimum: 1
      assert_select "[data-decklist-text][title='Kinnan, Bonder Prodigy']", minimum: 1
      assert_select "a[href^='javascript']", count: 0
    end

    test "the Judge Center's tables open each seated player's decklist" do
      get organizer_tournament_judge_calls_path(@tournament)
      assert_response :success
      assert_select "[data-judge-seats] a[data-decklist-link][href='https://moxfield.com/decks/abc123'][target=_blank]",
                    count: 1
      assert_select "[data-judge-seats] [data-decklist-text]", text: "Kinnan, Bonder Prodigy", count: 1
      assert_select "a[href^='javascript']", count: 0
    end
  end
end
