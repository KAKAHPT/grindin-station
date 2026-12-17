# Registration opens at a set time; unlisted events (owner, 2026-12-17)

## Why

The owner asked two things for tournaments and leagues:

1. keep registration shut (nobody registers, invited or not) until a set moment, then open by itself;
2. keep an event private, out of the lists, for whoever does not have its link.

Owner's picks (2026-12-17):

- while waiting, the event is visible, with the opening time where Register would be;
- an unlisted event's results count like any other event's (players' profiles, rankings, circuit points).

## Approaches considered

- **Opening time as a gate on the open state (chosen).** A column `events.registration_opens_at`. The event stays in
  Registration open; before that moment no one can register (`Event#accepts_registrations?` is false), and the pages
  say when it opens. No job and no state change: at that moment the same check lets people in. The page reloads
  itself at that moment, so Register appears without a tap.
- *A job that moves a draft to Registration open.* Keeps the event hidden while waiting: the owner chose visible.
- *A new state "scheduled".* Touches every state list (filters, desks, feeds, Discord) for no gain.

- **Unlisted as a flag left out of the lists (chosen).** A column `events.unlisted` (default false), scope
  `Event.listed`, applied where the site lists events to people who did not ask for that one event.
- *A visibility level beside draft.* Would hide the page too; the owner wants the link to work.

## Behaviour

### Registration opens at

- Tournament and league forms, Registration / Event section: an optional date and time. Blank = as today.
  It must fall before the event's end.
- Before that moment, while the event is in Registration open:
  - nobody registers or joins the waiting list (`Registrations::Enroll` refuses `NotYetOpen`: "Registration is not
    open yet." on the site and on Discord's /register; the organizer's Add player and the roster keep working);
  - the event page's Registration box and the league registration box say "Registration opens on 20 Dec at 18:00"
    (`[data-registration-opens]`) instead of the form; the page reloads itself at that moment (seconds counted by the
    server, a little random spread so a full room does not ask at once);
  - the state word reads "Opens 20 Dec, 18:00" in place of "Registration open" (event header, tickets, list rows);
    the organizer's tournament and league banners add "Registration opens on 20 Dec at 18:00." under the state
    (`[data-desk-opens]`);
  - a ticket has no Register button.
- Leagues: the same check comes before the league's own rule (open while in play).

### Unlisted

- Tournament and league forms: a checkbox "Unlisted: only people with the link see it".
- Left out of: /events (every row, featured strip, Upcoming, filters' choices), /events/upcoming, /tournaments,
  /leagues, the landing, the organizer's public page and the organizers list (events and their count), a circuit's
  page and cards (events, counts, next event), the Road to Euro page, the sitemap, the organizer's events feed
  (`/api/v1/organizers/:handle/events`), the feed (no result post, no player post about it).
- The organizer's tournament and league banners say "Unlisted" (`[data-desk-unlisted]`).
- Kept: the event's own pages (with `noindex` for search engines and no structured data), the players' My events,
  saved events, the organizer's desk and dashboard, admin pages, results everywhere results go (profiles, rankings,
  circuit standings, metagame).

## Left to the builder

- Texts in en / pt / es; tests for the gate, the pages and every list.
