# frozen_string_literal: true

require "test_helper"

module Play
  # Moxfield decks (2026-12-09): after the event, the Player path has a Games · Deck switch when the list is public.
  class StandingsDeckTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
      round = @tournament.rounds.create!(type: SwissRound, number: 1)
      round.update!(published: true, started_at: 1.hour.ago)
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => :draw })
      @player = round.pods.find_by!(number: 1).seatings.order(:order).first.event_participant
      @player.update_columns(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg", # rubocop:disable Rails/SkipsModelValidations
                             deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 2.days.ago)
      @tournament.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    end

    def path = play_standing_player_path(@tournament.slug, @player)

    test "deck tab shown after the event with sharing on" do
      get path
      assert_select "[data-path-switch] [data-path-tab=deck]"
      assert_select "[data-path-deck] [data-deck-list] [data-deck-group=Creature]"
      assert_select "[data-path-deck]", text: /#{Regexp.escape('As registered on')}/
      assert_select "[data-path-deck] a[href='https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg']"
    end

    test "deck tab hidden before the event finishes" do
      @tournament.update_columns(state: Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations
      get path
      assert_select "[data-path-switch]", count: 0
      assert_select "[data-path-deck]", count: 0
    end

    test "deck tab hidden with sharing off" do
      @player.player.user.update!(share_decklists: false)
      get path
      assert_select "[data-path-deck]", count: 0
    end

    test "guest decklist never public" do
      guest = @tournament.event_participants.create!(player_name: "Guest", accepted_terms: true)
      guest.update_columns(decklist: "https://moxfield.com/decks/Guest1", deck_snapshot: decks(:four_c_p).data) # rubocop:disable Rails/SkipsModelValidations
      assert_not guest.reload.decklist_public?
    end

    test "without a copy the link shows as the current version on Moxfield" do
      @player.update_columns(deck_snapshot: nil) # rubocop:disable Rails/SkipsModelValidations
      get path
      assert_select "[data-path-deck] [data-deck-list]", count: 0
      assert_select "[data-path-deck] a[href='https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg']",
                    text: /#{I18n.t('decks.current_version')}/
    end

    test "the final standings' decklist icon follows each player's choice" do
      get play_standings_path(@tournament.slug)
      assert_select "a[data-decklist-link][href='https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg']", count: 1
      @player.player.user.update!(share_decklists: false)
      get play_standings_path(@tournament.slug)
      assert_select "a[data-decklist-link]", count: 0
    end

    test "a league's final standings path shows the deck too" do
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      entry = league.event_participants.order(:created_at).first
      user = User.create!(name: "League Deck", email_address: "ld-#{SecureRandom.hex(3)}@example.com",
                          password: "password123", confirmed_at: Time.current)
      entry.update!(player: user.player)
      entry.update_columns(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg", # rubocop:disable Rails/SkipsModelValidations
                           deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 1.day.ago)
      league.update_columns(state: League.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
      get league_standing_player_path(league, entry)
      assert_select "[data-path-deck] [data-deck-list]"
    end

    test "the organizer's show decklists switch shows only for events under the old rule" do
      post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                              password: "password123" } }
      get edit_organizer_tournament_path(@tournament)
      assert_select "input[name='tournament[show_decklists]']", count: 0
      @tournament.update_columns(decklist_rule: "organizer") # rubocop:disable Rails/SkipsModelValidations
      get edit_organizer_tournament_path(@tournament)
      assert_select "input[name='tournament[show_decklists]'][type=checkbox]"
    end

    test "the account saves the share setting" do
      user = @player.player.user
      user.update!(password: "password123", confirmed_at: Time.current)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
      get account_path(section: "visibility")
      assert_select "input.switch[type=checkbox][name='user[share_decklists]'][checked]"
      patch account_path, params: { user: { share_decklists: "false" } }
      assert_not user.reload.share_decklists?
    end
  end
end
