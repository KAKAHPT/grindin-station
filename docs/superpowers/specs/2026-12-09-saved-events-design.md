# Saved events (2026-12-09)

Short design, from the owner's idea and answers on 2026-12-09.

## Intent

A player wants to follow an event before registering: the date is not set yet, they are waiting to see who enters,
or they only want to keep an eye on it. Today an event shows in My events only once you register or work in it.
The owner: "um botãozinho do lado direito em baixo para salvarmos … ia para os My Events, para uma tab que era os
eventos salvos … seguir determinados eventos mais ao detalhe."

## Decided by the owner

- A save button in the bottom-right corner of an event.
- A Saved tab on /my-events beside Upcoming · Past.
- Saving also notifies under the bell when:
  1. few places are left;
  2. the date is announced, if it was "to be announced".
- No notice for the top cut.
- **No notice when registration opens** (owner's choice, later the same day): an event opens registration only from
  draft, which players cannot see or save, and a public event with registration closed cannot reopen it. The owner
  chose to drop that notice rather than allow reopening.
- Everything in one go ("montar tudo de uma vez e montar bem").

## Calls made by Claude (stated to the owner)

- **"Few places"**: 5 places or fewer left, only for events with a player limit. A percentage gave odd numbers on
  small events. The owner was asked and answered "Concordas?", read as yes.
- **One notice of each kind per player and event**: kept on the save row, so closing and reopening registration does
  not notify twice.
- **Who gets a notice**: savers who are not registered in the event (a waiting-list entry counts as registered; a
  dropped one does not).
- **Saving is kept when the player registers**: the Saved tab and the notices skip events the player is registered in,
  so if they drop, the event comes back to Saved. Nothing is deleted by registering.
- **Signed-in players only**: the button for a visitor links to sign in.
- **Where the button shows**:
  - the bottom-right corner of the cover of every event ticket (`shared/_event_ticket`), the share button keeps the
    top-right;
  - the /events list rows;
  - the event header of a tournament's and a league's public page, left of the share button.

  The /events featured boxes keep a clean cover, as they do for share.
- **Leagues**: the few places notice applies; the date notice is tournaments only (leagues have no TBA).
- **Saved tab**: the saved events that are not finished and the player is not registered in, soonest first, as rows
  or tickets like the other tabs. Finished ones drop out of the tab (the row stays).
- **The bell's group**: a new group "saved" with a bookmark icon.
- **Privacy page**: lists saved events among the data kept.
- **Deleting**: an account or an event deletes its saves.

## Approaches considered

1. **A new `saved_events` table (user, event, notified kinds)** with the notices sent from where the event changes.
   Picked: plain, its own data, nothing existing changes meaning.
2. Reusing `follows` (user → user today) as a polymorphic follow. Rejected: it changes a working table and its
   indexes and every query that reads it, for no gain.
3. Notices checked by a recurring job scanning saved events. Rejected: late by up to the job's period and does work
   when nothing changed.

## How it works

- `saved_events`: `user_id`, `event_id`, `notified` (string array, default `{}`), timestamps; unique
  `[user_id, event_id]`.
- `POST /events/:id/save` and `DELETE /events/:id/save` (signed in, visible events only; drafts and canceled 404).
  The answer is a Turbo Stream that redraws every save button of that event on the page; without Turbo it redirects
  back.
- Notices (`SavedEvents::Notify`, kinds `saved_few_seats`, `saved_date_announced`, subject the event, link to the event
  page):
  - date announced: a tournament's `date_tba` goes from true to false (`after_update_commit` on Event);
  - few places: after a registration is created or stops waiting, when the places left are between 1 and 5 (an
    `after_commit` on EventParticipant, through a job so registration stays fast).
- Each notice goes once per save row (`notified` holds the kinds already sent).

## Not in this round

- E-mail. Push. A notice when the top cut starts.
- Saving from the featured boxes.
