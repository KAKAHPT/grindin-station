# frozen_string_literal: true

require "test_helper"

class DeckTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  LINK = "https://moxfield.com/decks/NewDeck123"
  SNAPSHOT = { "moxfield_id" => "NewDeck123", "name" => "Kinnan", "url" => "https://moxfield.com/decks/NewDeck123",
               "commanders" => ["Kinnan, Bonder Prodigy"], "color_identity" => "GU", "card_count" => 100,
               "cards" => [], "sideboard" => [], "moxfield_updated_at" => "2026-08-03T10:00:00Z" }.freeze

  test "add creates an importing deck and enqueues the job" do
    deck = nil
    assert_enqueued_with(job: Moxfield::ImportJob) { deck = Deck.add(users(:player_two), LINK) }
    assert_equal "NewDeck123", deck.moxfield_id
    assert_equal "importing", deck.state
  end

  test "add returns the same deck for the same link" do
    first = Deck.add(users(:player_two), LINK)
    assert_equal first, Deck.add(users(:player_two), "moxfield.com/decks/NewDeck123")
    assert_equal 1, users(:player_two).decks.count
  end

  test "add returns nil for a link that is not a Moxfield deck" do
    assert_nil Deck.add(users(:player_two), "https://archidekt.com/decks/1")
  end

  test "apply_import stores the snapshot, name and imported_at and marks ready" do
    deck = Deck.add(users(:player_two), LINK)
    freeze_time do
      deck.apply_import(SNAPSHOT)
      assert deck.reload.ready?
      assert_equal "Kinnan", deck.name
      assert_equal "GU", deck.data["color_identity"]
      assert_equal Time.current, deck.imported_at
      assert_nil deck.failure
    end
  end

  test "import_failed marks failed with the kind" do
    deck = Deck.add(users(:player_two), LINK)
    deck.import_failed(:unreadable)
    assert_equal %w[failed unreadable], deck.reload.slice(:state, :failure).values
  end

  test "refresh is refused within a minute" do
    deck = decks(:four_c_p)
    assert deck.refresh!
    assert_equal "importing", deck.state
    assert_not deck.refresh!
    travel 61.seconds do
      assert deck.refresh!
    end
  end

  test "fresh within seven days" do
    deck = decks(:four_c_p)
    assert deck.fresh?
    deck.imported_at = 8.days.ago
    assert_not deck.fresh?
  end
  test "a deck stuck importing for ten minutes can be added again" do
    user = users(:player_one)
    deck = user.decks.create!(moxfield_id: "NewDeck123", state: "importing")
    deck.update_column(:updated_at, 11.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
    assert_enqueued_with(job: Moxfield::ImportJob) { Deck.add(user, LINK) }
    assert deck.reload.importing?
    assert_operator deck.updated_at, :>, 1.minute.ago
  end

  test "a deck stuck importing reads as failed" do
    deck = users(:player_one).decks.create!(moxfield_id: "NewDeck123", state: "importing")
    assert_not deck.stuck?
    deck.update_column(:updated_at, 11.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
    assert deck.stuck?
  end
end
