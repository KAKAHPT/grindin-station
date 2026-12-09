# frozen_string_literal: true

require "test_helper"

class EventParticipantDeckTest < ActiveSupport::TestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = users(:player_one)
    @entry = Registrations::Enroll.call(event: @event, player: @user.player)
    @deck = decks(:four_c_p)
  end

  def finish! = @event.update_column(:state, "finished") # rubocop:disable Rails/SkipsModelValidations

  test "freeze_deck copies the snapshot, link and commanders" do
    freeze_time do
      @entry.freeze_deck(@deck)
      @entry.save!
      @entry.reload
      assert_equal @deck.data, @entry.deck_snapshot
      assert_equal Time.current, @entry.deck_snapshot_at
      assert_equal "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg", @entry.decklist
      assert_equal "Kraum, Ludevic's Opus / Tymna the Weaver", @entry.commander
      assert_equal @deck, @entry.deck
    end
  end

  test "removing a deck keeps the registration copy" do
    @entry.freeze_deck(@deck)
    @entry.save!
    @deck.destroy!
    @entry.reload
    assert_nil @entry.deck_id
    assert_equal "4CP", @entry.deck_snapshot["name"]
  end

  test "refreshing a deck keeps the registration copy" do
    @entry.freeze_deck(@deck)
    @entry.save!
    @deck.apply_import(@deck.data.merge("name" => "4CP v2", "card_count" => 99))
    assert_equal "4CP", @entry.reload.deck_snapshot["name"]
  end

  test "freeze_deck refuses a deck that is not ready" do
    @deck.update!(state: "importing")
    assert_raises(ArgumentError) { @entry.freeze_deck(@deck) }
  end

  test "an import onto the registration stores the copy" do
    @entry.update_columns(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg") # rubocop:disable Rails/SkipsModelValidations
    assert_equal "jrEYWVwmNkmcu1ykoAIHBg", @entry.moxfield_id
    @entry.apply_import(@deck.data)
    assert_equal "4CP", @entry.reload.deck_snapshot["name"]
    assert_equal "Kraum, Ludevic's Opus / Tymna the Weaver", @entry.commander
  end

  test "decklist_public? needs a finished event" do
    @entry.freeze_deck(@deck)
    @entry.save!
    assert_not @entry.decklist_public?
    finish!
    assert @entry.reload.decklist_public?
  end

  test "player rule follows the player's setting, read live" do
    @entry.freeze_deck(@deck)
    @entry.save!
    finish!
    @user.update!(share_decklists: false)
    assert_not @entry.reload.decklist_public?
  end

  test "organizer rule follows show_decklists" do
    @entry.freeze_deck(@deck)
    @entry.save!
    finish!
    @event.update_columns(decklist_rule: "organizer", show_decklists: false) # rubocop:disable Rails/SkipsModelValidations
    assert_not @entry.reload.decklist_public?
    @event.update_column(:show_decklists, true) # rubocop:disable Rails/SkipsModelValidations
    assert @entry.reload.decklist_public?
  end

  test "guest decklist never public" do
    guest = @event.event_participants.create!(player_name: "Walk-in", accepted_terms: true,
                                              decklist: "https://moxfield.com/decks/Guest1")
    finish!
    @event.update_columns(decklist_rule: "organizer", show_decklists: true) # rubocop:disable Rails/SkipsModelValidations
    assert_not guest.reload.decklist_public?
  end

  test "removed account decklist never public" do
    @entry.freeze_deck(@deck)
    @entry.save!
    finish!
    @user.update_column(:anonymized_at, Time.current) # rubocop:disable Rails/SkipsModelValidations
    assert_not @entry.reload.decklist_public?
  end
  test "a changed link without a new copy drops the old copy" do
    @entry.freeze_deck(@deck)
    @entry.save!
    @entry.update!(decklist: "https://moxfield.com/decks/Other999")
    assert_nil @entry.reload.deck_snapshot
    assert_nil @entry.deck_id
    assert_nil @entry.deck_snapshot_at
  end

  test "the same deck's link keeps the copy" do
    @entry.freeze_deck(@deck)
    @entry.save!
    @entry.update!(decklist: "moxfield.com/decks/#{@deck.moxfield_id}")
    assert_equal @deck.data["name"], @entry.reload.deck_snapshot["name"]
  end
end
