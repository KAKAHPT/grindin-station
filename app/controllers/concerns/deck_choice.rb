# frozen_string_literal: true

# The deck a player registers with (Moxfield decks, 2026-12-09), shared by tournament and league registrations.
# `event_participant[deck_id]` picks one of the player's own ready decks and freezes its copy on the entry; a pasted
# Moxfield link uses the player's deck for it when ready, starts its import when new (and asks to confirm once it is
# ready), is refused when Moxfield cannot read it, and is kept as a plain link when Moxfield is down or the import is
# off. deck_id is read here only, never mass-assigned.
module DeckChoice
  extend ActiveSupport::Concern

  private

  # nil when the entry may be saved, else the message refusing it.
  def apply_deck_choice(entry, link:)
    deck_id = params.dig(:event_participant, :deck_id).presence
    if deck_id && !new_link_typed?(entry, deck_id, link)
      return choose_deck(entry, current_user.decks.find_by(id: deck_id))
    end
    return if link.blank? || !Moxfield.enabled? || unchanged_copy?(entry, link)

    pasted_link_choice(entry, link)
  end

  def pasted_link_choice(entry, link)
    public_id = Moxfield.public_id(link) or return # not Moxfield's: the entry's own validation answers
    deck = current_user.decks.find_by(moxfield_id: public_id)
    return new_deck_choice(link) if deck.nil? || deck.stuck?
    return choose_deck(entry, deck) if deck.ready?

    waiting_deck_choice(deck)
  end

  # A deck of My decks not ready yet: unreadable is refused, failed or Moxfield down keeps the plain link as before.
  def waiting_deck_choice(deck)
    return t("decks.failure.unreadable") if deck.failure == "unreadable"

    t("decks.choice.importing") unless deck.failed? || Moxfield.down?
  end

  # A deck for an event goes first in the Moxfield queue; a blocked player or one with MAX_WAITING decks waiting is
  # refused (Moxfield::Guard).
  def new_deck_choice(link)
    blocked = Moxfield::Guard.blocked_until(current_user)
    return Moxfield::Guard.blocked_message(blocked) if blocked
    if Deck.busy?(current_user)
      return Moxfield::Guard.refuse(current_user, t("decks.waiting_full", count: Deck::MAX_WAITING))
    end

    Deck.add(current_user, link, priority: :event)
    t("decks.choice.importing") unless Moxfield.down? # down: the plain link now, the copy can be confirmed later
  end

  # The select still shows the registered deck but the player typed another deck's link: the link wins.
  def new_link_typed?(entry, deck_id, link)
    typed = Moxfield.public_id(link)
    entry.persisted? && deck_id.to_s == entry.deck_id.to_s && typed.present? &&
      typed != Moxfield.public_id(entry.decklist_was)
  end

  def choose_deck(entry, deck)
    return t("decks.choice.not_yours") if deck.nil?
    return t("decks.choice.not_ready") unless deck.ready?

    entry.freeze_deck(deck)
    nil
  end

  # Saving the same link again keeps the copy already frozen, even if the deck left My decks since.
  def unchanged_copy?(entry, link)
    entry.persisted? && entry.deck_snapshot.present? &&
      Moxfield.public_id(link) == Moxfield.public_id(entry.decklist_was)
  end

  # Registrations::Enroll makes the entry; the frozen copy chosen on the form goes onto it.
  def copy_deck_to(entry, from:)
    return if from.deck_snapshot.blank?

    entry.update_columns(deck_id: from.deck_id, deck_snapshot: from.deck_snapshot, # rubocop:disable Rails/SkipsModelValidations
                         deck_snapshot_at: from.deck_snapshot_at)
  end
end
