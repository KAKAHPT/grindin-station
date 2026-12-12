# Judge Center tools: notes, deck checks, staff messages (2026-12-12)

Approved by the owner in chat on 2026-12-12 from mockups (`public/zz-judge-tools.html`, not committed), with one
change asked: each seat keeps only its number, name, small markers and a ⋯ button that opens the actions.

## Why

Another platform (FairPair) gives judges notes, deck checks and staff messages. The owner wants Grindin's Judge
Center to have them, "super easy to use and to understand", with no bugs left, concurrency included.

## What

- **Seat row** (Judge Center tables and call cards, tournaments and leagues): seat, name (opens the player sheet),
  markers only when there is something (✎N notes, ✓ / ✗ latest deck check, ⚠N penalties) and a ⋯ menu: Player
  sheet, Give penalty, View decklist, Deck check, Write note. The table title has a ⋯: Table note, Remove 5 minutes.
  The footer keeps Open call and +5 min. On phones the menus open as a sheet from the bottom.
- **Player sheet** (modal): tabs Notes · Deck checks · Penalties. Notes: write one (≤ 1000 characters), list newest
  first with author, round, table and time. A **table sheet** does the same for a table's notes.
- **Deck check** (modal): the registered deck copy (`deck_snapshot`) grouped by type, or its link, or "no decklist";
  a running clock from opening; result **All good** or **Problem found** (text required) → saved, then the penalty
  form opens filled in (Tournament Error, Deck Problem, the text).
- **Latest notes** in the Judge Center's side column: the event's last notes and deck checks.
- **Message the team**: the Message players dialog for the staff: the event's owner and its staff organizers and
  judges (the people who can open the Judge Center), all or the chosen ones, never the sender; ready-made messages;
  one bell notice each (`staff_message`, opens the Judge Center).

## Rules

- Notes and deck checks are seen and written only by the event's organizers and judges, never by players, and stay
  inside that event. Notes and deck checks are never edited or deleted (a record of what happened).
- Concurrency: notes, deck checks and messages are inserts only; nothing is read-modify-written. Every new note or
  deck check refreshes every open Judge Center of the event; the modal frame is permanent on Judge Center pages, so a
  refresh never closes a dialog someone is typing in. Forms disable while sending (no double rows).
- Ids from the request are always looked up inside the event (404 otherwise).
- Audited: `judge_note_added`, `deck_check_recorded`, `staff_message_sent`. Privacy page mentions judge notes.

## Approaches considered

1. **Chosen**: new tables `judge_notes`, `deck_checks`; staff messages reuse `event_messages` with `to_staff`.
2. Notes as infractions with a "note" penalty: mixes records that change standings with plain notes. Rejected.
3. Separate staff chat with threads: more than asked. Rejected.

## Left to the builder

Exact copy in en/pt/es, icons, the deck check without a copy (link or nothing: same result form).
Not now: push notifications to phones, notes visible across events, scorekeepers in staff messages (they cannot
open the Judge Center).
