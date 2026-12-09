# frozen_string_literal: true

# The registration's frozen copy of a Moxfield deck (2026-12-09). Confirming a deck from My decks copies its snapshot
# here, so a later Refresh or a removal from My decks never changes what the event registered. A staff entry with a
# pasted link is imported straight onto the registration (Moxfield::ImportJob target).
class EventParticipant < ApplicationRecord
  module DeckCopy
    extend ActiveSupport::Concern

    included do
      belongs_to :deck, optional: true
      before_save :drop_stale_copy, if: :stale_copy_possible?
    end

    def freeze_deck(deck)
      raise ArgumentError, "the deck is not ready" unless deck.ready?

      self.deck = deck
      self.decklist = deck.data["url"]
      self.deck_snapshot = deck.data
      self.deck_snapshot_at = Time.current
      self[:commander] = commanders_from(deck.data) || commander
    end

    # Import target (Moxfield::ImportJob).
    def moxfield_id = Moxfield.public_id(decklist)

    def apply_import(snapshot)
      update_columns(deck_snapshot: snapshot, deck_snapshot_at: Time.current, updated_at: Time.current, # rubocop:disable Rails/SkipsModelValidations
                     commander: commander.presence || commanders_from(snapshot))
    end

    # A Moxfield link without the frozen copy (older registrations, Moxfield down): asked to confirm the deck.
    def deck_unconfirmed? = decklist.present? && deck_snapshot.nil?

    # A staff entry keeps its plain link when Moxfield cannot be read; nothing to store.
    def import_failed(_kind) = nil

    # Whether the registered list may be shown to everyone: only once the event is finished, never for guests or
    # removed accounts; events finished before 2026-12-09 follow the organizer's switch, the rest the player's choice
    # (read live, so turning it off later hides it again).
    def decklist_public?
      return false unless event.finished? && decklist.present?

      user = player&.user
      return false if user.nil? || user.anonymized_at.present?

      event.decklist_rule == "organizer" ? event.show_decklists? : user.share_decklists?
    end

    private

    # A changed link never sits beside the old deck's copy: judges and the public would see the wrong list. A new
    # copy (freeze_deck, the staff import) comes with the new link, or the entry keeps the plain link.
    def stale_copy_possible?
      will_save_change_to_decklist? && !will_save_change_to_deck_snapshot? && deck_snapshot.present?
    end

    def drop_stale_copy
      return if Moxfield.public_id(decklist) == Moxfield.public_id(deck_snapshot["url"])

      self.deck_snapshot = nil
      self.deck_snapshot_at = nil
      self.deck = nil
    end

    def commanders_from(snapshot) = Array(snapshot["commanders"]).first(2).join(" / ").presence
  end
end
