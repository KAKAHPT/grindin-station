# Metagame tab for finished tournaments

Owner, 2026-12-10. TopDeck shows a Metagame tab on a finished event (Top cut, Commanders, Cards); Grindin gets its own,
prettier, with the same structure. The owner picked mockup A, "Podium" (scratchpad `mockups/metagame.html`).

## Intent
After a tournament closes, players and the community want to see who won, with what, and what the field played.

## Decisions (owner)
- Tournaments only (not leagues). The tab appears only once the tournament is finished; the champion leads it.
- Look: option A. A large champion card with the commanders' art; the finalists as cards; the rest of the cut as small
  cards; commanders as cards with a bar (players, meta share, pod win %, record W-L-D, top cut %); most played cards with
  their image and the share of decks.
- Clicking a player opens their decklist in the four views of My decks (decks/_cards), only when the list is public
  (EventParticipant#decklist_public?). A private list keeps its commander only.
- Card shares count every frozen list (deck_snapshot), private ones too: only totals show, never whose list.
- Built on request, no new table (approach 1); the card and commander totals are cached and recomputed when a
  participant or a result changes.

## Calls made by the builder
- Top cut = participants seated in a SingleEliminationRound or advanced in one (as Profiles::History). Finalists = those
  seated in the last cut round, champion excluded. No cut: the first eight of the final standings.
- Commander groups by the commander text (EventParticipant#commander_text), names sorted, so "Tymna / Kraum" and
  "Kraum / Tymna" are one row. Entries without a commander are left out of the commander rows.
- Record and pod win % count every current result (Swiss and cut), like TopDeck: W / (W + L + D).
- Commander art: the frozen list's Scryfall ids when there is one; otherwise Scryfall's named-card image by name.
- Phones: one column; the decklist panel is the My decks one.

## Non-goals
Leagues; history across events (the Rankings pages); any change to how lists are frozen or shared.
