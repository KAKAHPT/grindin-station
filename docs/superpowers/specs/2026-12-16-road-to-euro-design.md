# Road to the cEDH European Championship (design, 2026-12-16)

## Intent

Organizers want a simple public place that shows which tournaments give tickets to the cEDH European Championship
and who won them. Any organizer marks their own tournament as a qualifier and says how many tickets it gives; once the
tournament is over, the organizer says who took each ticket. Players see, in one page, where they can still win a
ticket and who already has one.

This is a new module, apart from the existing `euro` module. The `euro` module is a ticket-distribution tool with a
hierarchy (Country Host TO → country TOs → regional TOs, pools, approvals); its tickets can be used here or on other
platforms. The owner wants both: the old one stays exactly as it is, and nothing here reads or writes its tables
(apart from showing the championship's name, logo and banner, see Page).

## Goals

- An organizer marks a tournament as a qualifier, with a number of tickets, when creating it or later in Settings.
  No limits on how many tournaments or tickets, no approval.
- After the tournament finishes, the organizer picks who took each ticket in Settings (the owner: "we cannot know
  whether the winner already had a ticket and it passed to the next player, so it is up to the organizer").
- A public page "Road to the cEDH European Championship": figures (qualifier events, tickets, tickets given, players
  qualified), the events with their tickets (upcoming, played), and the players who won tickets.
- When a ticket did not go to the winner, the page says so: "Won by X · ticket went to Y".
- Its own module switch (`road`), on Admin → Modules like the others.

## Non-goals

- No link to the `euro` module's tickets, pools, roles or approvals.
- No automatic holders from the final standings, no pass-down rule.
- No bell notice to the player, no line on the tournament's own page, no seasons (see Later).
- Leagues and 1v1 tournaments are never qualifiers (cEDH tournaments only).

## Anti-goals

- Nothing on the existing pages changes look or behaviour, phones above all (owner's standing rule).
- The organizer's tournament form must keep working exactly as today for a tournament that is not a qualifier.

## Approaches considered

1. **Automatic holders from the final places** (top N, optionally skipping players who already hold one). Zero work
   for the organizer, but the site cannot know about tickets won elsewhere. Rejected by the owner.
2. **Organizer picks each holder after the end** (chosen). The organizer knows who already had a ticket and who
   declined; the site only records and shows it.
3. **Reuse the `euro` module's events and tickets.** Rejected: the owner wants the two apart, and the `euro` chain
   needs roles and approvals.

## What gets built

### Module

- `road` in `Features::NAMES` and `config/features.yml`: `shared: false` (off on the real site), `test: true`,
  `staging: true`. Name on Admin → Modules: "Road to Euro" (en/pt/es).
- Every route of the public page sits inside `constraints(Features.constraint(:road))`; links to it are wrapped in
  `Features.on?(:road)`. The organizer's fields and the holders card also show only while the module is on; their
  routes sit inside the same constraint. `test/integration/launch_phase_test.rb` keeps passing (the module is off in
  the launch set).

### Data

- `events.road_ticket_count` integer, null = not a qualifier. Valid: blank, or a whole number 1..999 (999 is only a
  guard against typos, not a limit). Allowed only on a multiplayer `Tournament` (a league or a 1v1 tournament is
  refused).
- `events.road_excluded` boolean, default false, not null: a site admin took the tournament off the Road.
- Table `road_tickets`: `event_id` (fk, cascade), `event_participant_id` (fk, cascade), `number` (1..N, the ticket's
  order), `given_by_id` (fk users, nullify), timestamps. Unique `[event_id, number]` and
  `[event_id, event_participant_id]` (one ticket per player per event). Model `RoadTicket`.
- Lowering the count below the tickets already given is refused (the organizer takes holders out first).
- A player may hold tickets from several events: the organizer decides, the site does not stop it.

### Organizer side

- **Tournament form** (New and Settings, `organizer/tournaments/_form`): a new section "Road to the cEDH European
  Championship" with a checkbox "This tournament gives tickets" and, shown when ticked, "Tickets" (number). Unticked
  saves the count as null. Only for multiplayer tournaments, only while the module is on. `road_ticket_count` is added
  to `Tournament::SETTINGS_ATTRIBUTES`. A tournament taken off by an admin shows a short note instead of the fields.
- **Ticket holders card** on the Settings tab (organizer role, as Settings itself), under the form, only for a
  qualifier that is finished: one row per ticket ("Ticket 1", "Ticket 2", …), each a select of the event's players
  in final-standings order ("3rd · Name"), blank = "Not given yet"; Save. `PATCH
  /organizer/tournaments/:id/road_tickets` (`Organizer::RoadTicketsController`), through a service
  `Road::Tickets::Save` (replaces the event's rows in one transaction, refuses the same player twice and a player not
  in the event, audited `road_tickets_saved` with the holders' participant ids). Before the end the card says the
  holders are picked once the tournament is over.
- A reopened tournament keeps its holders; the card comes back when it finishes again.
- **A qualifier never finished on the site** (run elsewhere, abandoned, forgotten; builder's call, 2026-12-16): the
  holders card also opens once the tournament's start date has passed. The select lists every enrolled player (not
  the waiting list): those with a final place first, in place order ("3rd · Name"), then the others by name; the
  place shows only when known.

### Public page

- `/road-to-euro` (`RoadController#show`, `allow_unauthenticated_access`, layout `public`), in the sitemap while on.
- **Top bar (owner's option A, 2026-12-16)**: the bar is full (`test/system/topbar_tablet_menu_test.rb`: with every
  module on it needs about 1270 px of 1280). With `road` on and `euro` off, the bar has a plain "Road to Euro" link
  (sprite icon `ticket`, added to `icons.svg`) where the Euro link would be. With both on, the bar shows one entry
  "Euro" (trophy icon) in that place: on computers (from 1280 px) a small glass menu under it on hover, focus or tap
  with "cEDH European Championship" and "Road to Euro"; in the drawer (phones and below 1280 px) the two links are
  listed as two ordinary lines. The entry is marked as the open page on /euro, /euro/news/… and
  /road-to-euro. With only `euro` on, nothing changes. The tablet test keeps passing with every module on.
- Head: the title "Road to the cEDH European Championship", a lead, the Final's dates and place when the
  championship row has them (`Euro::Championship.current`: name, dates, city, country, logo, banner: shared with
  /euro so the two stay the same championship), and a link to /euro while the `euro` module is on.
- Figures: qualifier events, tickets, tickets given, players qualified (distinct people).
- Tabs `?tab=events|qualified` (phones: `shared/_tabs_drawer`, as /euro). Country filter `?country=` on both: events
  by the event's country, players by the player's country.
- **Events**: Upcoming · Played (`?show=played`). Listed: visible (`Tournament.visible`), multiplayer, with a count,
  not `road_excluded`. Upcoming = not finished and its date today or later (or date TBA), soonest first, TBA last;
  Played = finished, or its date has passed, newest first (a past one not finished shows no winner until it is).
  Upcoming row: date, name (link to the tournament), city and flag, organizer, "N tickets". Played row: the same,
  then "Won by X" (final place 1), then each given ticket "Ticket N · Y (3rd)"; when the winner holds none of the
  tickets the line reads "Won by X · ticket went to Y" for the first ticket; tickets not yet given "N tickets still to
  be given" (amber).
- **Qualified**: one row per given ticket: player (name always; @handle and link only for a public profile, as
  /euro), the player's country flag, event, place, the event's date. Newest event first, 50 a page.
- A site admin sees "Take off the Road" on each event row (`PATCH /admin/road/events/:id`, `Admin::RoadEventsController`,
  `to=out|in`, audited `road_event_excluded` / `road_event_included`) and a "Taken off" list at the foot to bring one
  back. Non-admins get 404. A tournament taken off counts nowhere on the page (events, qualified players, figures);
  its holders stay stored and come back if an admin puts it back; while it is off the organizer sees a note instead
  of the ticket fields and the holders card (builder's call, 2026-12-16).
- Look: the /euro page's glass (hero band, figures row, glass cards, tables); no page scrolls sideways at 390 and
  360 px; texts en/pt/es with parity.

## Constraints

- Rails 8, Tailwind 4, Herb, i18n en/pt/es parity, TDD, monochrome + gold #e9d58c, no emoji.
- New audit actions go in `AuditEvent::ACTIONS` and `test/models/audit_event_test.rb`.
- Layout-only rule for existing pages: the tournament form gains a section but nothing else in it moves.

## Left to the builder

- Class and partial names beyond those above, CSS class prefix (`.rd-*` suggested), the exact texts.
- The lead's wording and the empty states ("No qualifier yet").

## Later (not in this work)

- A line on the tournament's own page ("Gives 4 tickets to the cEDH European Championship").
- A bell notice to a player who gets a ticket.
- Seasons: once a second championship comes, the page needs a season or a start date.
