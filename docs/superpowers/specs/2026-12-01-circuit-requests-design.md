# Circuits open to other organizers (join requests): design

Date: 2026-12-01. Owner's decisions are marked **(owner)**; the rest are my calls, approved with "Segue".

## Why

A circuit (e.g. cEDH PT's national circuit) gathers events run by several organizers. Today an event can only join a
circuit of its own organizer. The owner wants other organizers to ask for their events to join, and the circuit's
owner to approve or decline **(owner)**; an approved event plays under the circuit's points rules **(owner)**.

## Decisions

- **Who can ask (owner, option A):** only circuits whose owner switched on "Accepts requests from other organizers"
  (circuit edit, off by default).
- **Asking:** the event form's Circuit field lists "My circuits" and "Open to requests". Picking an own circuit joins
  at once (as today); picking another organizer's open circuit sends a request and the event stays out until
  approved. The form shows the pending request with a Cancel link. One pending request per event; a new choice
  replaces it; blank or an own circuit cancels it.
- **Deciding:** the circuit's organizer page gets a Requests card (event, organizer, players, date; Approve /
  Decline). Approving puts the event in the circuit (its points rules apply; a finished event rebuilds standings).
- **Leaving:** the circuit owner can remove another organizer's event; the event's organizer can pick no circuit.
- **Notices:** the circuit owner is notified of a request; the event's organizer of the decision (in-app bell).
- **Safety:** `Event` still refuses another organizer's circuit unless an approved request exists for that event and
  circuit; only the circuit's owner decides; only the event's organizer asks or cancels. Audited.

## Data

- `circuits.accepts_requests` boolean, default false.
- `circuit_requests`: circuit, event, requested_by (user), status (pending / approved / declined / canceled),
  decided_by (user, null), decided_at; one pending per event (partial unique index).

## Non-goals

Invitations, per-event point overrides, requests from staff who are not the event's organizer.
