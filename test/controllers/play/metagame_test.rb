# frozen_string_literal: true

require "test_helper"

module Play
  # The Metagame tab (owner, 2026-12-10): only for a finished tournament, the champion first; a player's decklist
  # opens in the My decks card views when that list is public.
  class MetagameTest < ActionDispatch::IntegrationTest
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @event.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
      round = @event.rounds.create!(type: SwissRound, number: 1)
      round.update!(published: true, started_at: 1.hour.ago)
      TournamentBuilder.play_round!(@event, winners: { 1 => 0, 2 => 0 })
      @entries = Feeds::Standings.ranked(@event, EventParticipant.standings_for(@event))
      @entries.each_with_index { |entry, i| entry.update_columns(final_position: i + 1) } # rubocop:disable Rails/SkipsModelValidations
      @champion = @entries.first
      link = "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg"
      snapshot = decks(:four_c_p).data.deep_dup
      snapshot["cards"].first.delete("scryfall_id") # a list imported before the card views
      @champion.update_columns(commander: "Kinnan, Bonder Prodigy", decklist: link, # rubocop:disable Rails/SkipsModelValidations
                               deck_snapshot: snapshot, deck_snapshot_at: 2.days.ago)
    end

    def finish!
      @event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    end

    test "no tab and 404 before the tournament is finished" do
      get play_metagame_path(@event.slug)
      assert_response :not_found

      get play_standings_path(@event.slug)
      assert_select "a[href=?]", play_metagame_path(@event.slug), count: 0
    end

    test "a finished tournament shows the champion, the commanders and the cards, with the tab" do
      finish!
      get play_metagame_path(@event.slug)
      assert_response :success

      assert_select "nav[data-play-tab-row] a.on[href=?]", play_metagame_path(@event.slug)
      assert_select "[data-meta-champion]", text: /#{Regexp.escape(@champion.name)}/
      assert_select "[data-meta-champion]", text: /Kinnan, Bonder Prodigy/
      assert_select "[data-meta-commander]", text: /Kinnan, Bonder Prodigy/
      assert_select "[data-meta-card]", minimum: 1
      assert_select "[data-meta-top] [data-meta-player]", 7
    end

    test "a public list opens in the card views; a private one has no link and answers 404" do
      finish!
      get play_metagame_path(@event.slug)
      deck = play_metagame_deck_path(@event.slug, @champion)
      assert_select "a[data-turbo-frame=deck_cards][href=?]", deck

      get deck, headers: { "Turbo-Frame" => "deck_cards" }
      assert_response :success
      assert_select "turbo-frame#deck_cards [data-deck-cards] [data-deck-view=stacks]"

      assert_select "[data-deck-refresh-note]", count: 0 # only the deck's owner can refresh it

      @champion.player.user.update!(share_decklists: false)
      get play_metagame_path(@event.slug)
      assert_select "a[href=?]", deck, count: 0
      get deck, headers: { "Turbo-Frame" => "deck_cards" }
      assert_response :not_found
    end
  end
end
