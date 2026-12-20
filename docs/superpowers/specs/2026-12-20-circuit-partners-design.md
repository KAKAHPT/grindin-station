# Circuit partners on the public circuit page (owner, 2026-12-20)

## Why

The cEDH PT season 2027 is one circuit run by cEDH PT with other organizers as partners. The owner creates the
events, puts each partner on the event's Staff with the Organizer role (that role edits the event and runs it; only
the owner changes the Staff), and other organizers can also ask their own events into the circuit (Requests card,
`CircuitRequest`). Players should see on the circuit's page who organizes the circuit, without the page growing:
the standings are below and it is already long.

## What the player sees (owner's final picks on the local mock, 2026-12-20)

- On `/circuits/:id`, between the top part (next events, points tiers) and the circuit's info card and standings
  (`cx-row`), with no box: "Organizers" with "1 host · N partners" beside it, then one row of small round raised
  logos (32 px; the host first with a gold ring, then the partners, 10 at most) and, after them, the plain words
  "See all" (no button, no box; underlined), which read "Close" while open.
- See all opens, under the row, every organizer as its logo (56 px, round, the host with a gold ring) with, beside
  it, the word Host (gold) or Partner, the name (one line, cut with an ellipsis) and the link "See organizer
  profile" to `/o/:handle` (only while the `organizers` module is on and the user has a handle). No boxes. At most
  5 per row, then the next row; 3 from 900 to 1279 px, 2 from 640 to 899 px, 1 on phones.
- A logo's name shows on hover (`title`). Without a logo: the organizer's picture rule (`EventOrganizer#picture`,
  logo else the person's avatar), else initials.
- Phones: the "1 host · N partners" line goes under "Organizers"; the logos wrap; nothing scrolls sideways at 360 px.
- With no partner the line is not drawn: the page stays exactly as today.
- The info card's "Organized by" pill stays as it is.
- Also asked the same day: the standings' green blinking dot and "Updated after every event" leave the circuit page
  (all circuits).

## Who counts

- Host: the circuit's `event_organizer`.
- Partner: an approved organizer account (`EventOrganizer`, not suspended, its user not removed) other than the host
  that is either the owner of one of the circuit's events or, through its user, on the Staff of one of them with the
  role `organizer`. A person on the Staff without an organizer account does not count (owner's helpers on the day),
  nor do judges, scorekeepers and casters.
- The events are the ones the page already lists (`visible.listed`: no draft, canceled, unlisted, or suspended
  organizer's unfinished event). One partner appears once however many events they are in.
- Order: host, then partners by their next event still to come (soonest first), then those with none, by name.

## Approaches

- A: a full card of organizers above the standings. Clear, but tall (owner: too much room).
- C: a line in the info card opening a dialog. Small, but the names hide behind a tap.
- D (chosen): the logos in one slim line at the top with See all opening the organizers, logo beside text.

## Non-goals

No change to the Staff page, roles, Requests, the organizer's circuit page, the circuit card on lists, or the
feeds. No choice per staff member of "organizer or person". No new table.

## Constraints

- Owner: nothing existing may break; the phone is critical. en/pt/es parity; monochrome + gold #e9d58c; no emoji.
- The whole circuit page is behind the `circuits` module (off on the real site today, on in staging).
- No N+1 (Prosopite in tests): the partners and their logos in a fixed number of queries.
