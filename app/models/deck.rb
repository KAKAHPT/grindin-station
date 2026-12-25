# frozen_string_literal: true

# A Moxfield deck in a player's My decks (2026-12-09). `data` is the snapshot the last import brought over
# (Moxfield::Client#fetch); a registration copies it when the player confirms, so later refreshes or a removal here
# never change what an event registered.
class Deck < ApplicationRecord
  STATES = %w[importing ready failed].freeze
  FAILURES = %w[unreadable unavailable].freeze
  FRESH_FOR = 7.days
  REFRESH_EVERY = 1.minute
  # An import that has not answered in this time (a lost job) counts as failed: Try again and Remove show again.
  STUCK_AFTER = 10.minutes
  # New imports a player may start in a minute (My decks and registration boxes alike).
  IMPORTS_PER_MINUTE = 10
  # Decks a player may have waiting for Moxfield at once, so nobody fills the site's one queue (owner, 2026-12-09).
  MAX_WAITING = 3

  belongs_to :user

  validates :moxfield_id, presence: true, uniqueness: { scope: :user_id }
  validates :state, inclusion: { in: STATES }
  validates :failure, inclusion: { in: FAILURES }, allow_nil: true

  scope :ready, -> { where(state: "ready") }

  # The player's deck for this link, created (and imported) when new or failed before; nil for any other site's link.
  def self.add(user, link, priority: :new_deck)
    public_id = Moxfield.public_id(link) or return nil
    deck = user.decks.find_or_initialize_by(moxfield_id: public_id)
    return deck if deck.persisted? && !deck.failed?

    deck.update!(state: "importing", failure: nil, updated_at: Time.current)
    Moxfield::ImportJob.enqueue(deck, priority)
    deck
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid # sent from two devices at once
    user.decks.find_by(moxfield_id: public_id) || raise
  end

  # Whether adding this link starts an import (a new deck, or one that failed or got stuck), as add decides.
  def self.new_import?(user, link)
    public_id = Moxfield.public_id(link) or return false
    deck = user.decks.find_by(moxfield_id: public_id)
    deck.nil? || deck.failed?
  end

  # Whether the player already has MAX_WAITING decks waiting for Moxfield (a stuck import no longer counts).
  def self.busy?(user)
    user.decks.where(state: "importing", updated_at: STUCK_AFTER.ago..).count >= MAX_WAITING
  end

  def stuck? = state == "importing" && updated_at.present? && updated_at < STUCK_AFTER.ago
  # The state the pages show: a stuck import reads as failed.
  def status = stuck? ? "failed" : state
  def ready? = state == "ready"
  def importing? = status == "importing"
  def failed? = status == "failed"
  def refreshable? = refreshed_at.nil? || refreshed_at < REFRESH_EVERY.ago
  def url = Moxfield.deck_url(moxfield_id)

  # Seconds until the next Refresh is allowed (0 when it is).
  def refresh_wait = refreshable? ? 0 : (refreshed_at + REFRESH_EVERY - Time.current).ceil

  def refresh! # rubocop:disable Naming/PredicateMethod
    return false unless refreshable?

    update!(state: "importing", failure: nil, refreshed_at: Time.current)
    Moxfield::ImportJob.enqueue(self, :refresh)
    true
  end

  # Import target (Moxfield::ImportJob).
  def apply_import(snapshot)
    update!(data: snapshot, name: snapshot["name"].presence || name, state: "ready", failure: nil,
            imported_at: Time.current)
    broadcast_card
  end

  def import_failed(kind)
    update!(state: "failed", failure: kind.to_s)
    broadcast_card
  end

  private

  def broadcast_card = broadcast_replace_later_to([user, :decks], partial: "decks/deck", locals: { deck: self })
end
