# frozen_string_literal: true

# A Moxfield deck in a player's My decks (2026-12-09). `data` is the snapshot the last import brought over
# (Moxfield::Client#fetch); a registration copies it when the player confirms, so later refreshes or a removal here
# never change what an event registered.
class Deck < ApplicationRecord
  STATES = %w[importing ready failed].freeze
  FAILURES = %w[unreadable unavailable].freeze
  FRESH_FOR = 7.days
  REFRESH_EVERY = 1.minute

  belongs_to :user

  validates :moxfield_id, presence: true, uniqueness: { scope: :user_id }
  validates :state, inclusion: { in: STATES }
  validates :failure, inclusion: { in: FAILURES }, allow_nil: true

  scope :ready, -> { where(state: "ready") }

  # The player's deck for this link, created (and imported) when new or failed before; nil for any other site's link.
  def self.add(user, link)
    public_id = Moxfield.public_id(link) or return nil
    deck = user.decks.find_or_initialize_by(moxfield_id: public_id)
    return deck if deck.persisted? && !deck.failed?

    deck.update!(state: "importing", failure: nil)
    Moxfield::ImportJob.perform_later(deck)
    deck
  end

  def ready? = state == "ready"
  def importing? = state == "importing"
  def failed? = state == "failed"
  def fresh? = imported_at.present? && imported_at >= FRESH_FOR.ago
  def refreshable? = refreshed_at.nil? || refreshed_at < REFRESH_EVERY.ago
  def url = Moxfield.deck_url(moxfield_id)

  # Seconds until the next Refresh is allowed (0 when it is).
  def refresh_wait = refreshable? ? 0 : (refreshed_at + REFRESH_EVERY - Time.current).ceil

  def refresh! # rubocop:disable Naming/PredicateMethod
    return false unless refreshable?

    update!(state: "importing", failure: nil, refreshed_at: Time.current)
    Moxfield::ImportJob.perform_later(self)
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
