# Road to the cEDH European Championship (design, 2026-12-16)

## Intent

Organizers want a simple public place that shows which tournaments give tickets to the cEDH European Championship
and who won them. Any organizer marks their own tournament as a qualifier and says how many tickets it gives; once the
tournament is over, the organizer says who took each ticket. Players see, in one page, where they can still win a
ticket and who already has one.

This is a new module, apart from the existing `euro` module. The `euro` module is a ticket-distribution tool with a
hierarchy (Country Host TO → country TOs → regional TOs, pools, approvals); its tickets can be used here or on other
platforms. The owner wants both: the old one stays exactly as it is, and nothing here reads or writes its tables.

The look was decided on pictures in the owner's Chrome (versions 1 to 8 of the Road mockups, 2026-12-16); this
document records every decision made there.

## Goals

- An organizer marks a tournament as a qualifier, with a number of tickets, when creating it or later in Settings.
  No limits on how many tournaments or tickets, no approval.
- After the tournament finishes, the organizer picks who took each ticket in Settings (the owner: "we cannot know
  whether the winner already had a ticket and it passed to the next player, so it is up to the organizer").
- The organizer is told at once when a qualifier ends: a bell notice and a clear card on the Organizer dashboard
  that stays until every ticket has a holder (owner, later on 2026-12-16).
- If nobody picks within 7 days, Grindin gives the empty tickets by the final standings, passing over players who
  already hold a Road ticket on Grindin; only for a tournament played on Grindin Station (owner, later on 2026-12-16:
  3 days was too little; every text that mentions it says it applies only to tournaments played on Grindin Station,
  the others are filled in by hand).
- A public page "Road to the cEDH European Championship": figures (qualifier events, tickets, tickets given, players
  qualified), the events with their tickets (upcoming, played), the commanders that won qualifiers and the players
  who won tickets.
- A qualifier is seen where people already look: its event ticket in the lists, its own event page and its
  organizer's page.
- The championship's logo is crisp everywhere (owner: "mega boa qualidade").
- Its own module switch (`road`), on Admin → Modules like the others.

## Non-goals

- No link to the `euro` module's tickets, pools, roles or approvals (a ticket held there does not count here).
- No automatic pick for a tournament not finished on the site: the site does not know its places.
- No bell notice to the player, no seasons (see Later).
- Leagues and 1v1 tournaments are never qualifiers (cEDH tournaments only).

## Anti-goals

- Nothing on the existing pages changes look or behaviour, phones above all (owner's standing rule). Where this work
  adds to an existing page (event ticket, event page, organizer page, dashboard, tournament form), only the addition
  is new: nothing already there moves, and only while the module is on and the event is a qualifier.
- The organizer's tournament form must keep working exactly as today for a tournament that is not a qualifier.

## Approaches considered

1. **Automatic holders from the final places** (top N, optionally skipping players who already hold one). Zero work
   for the organizer, but the site cannot know about tickets won elsewhere. Rejected by the owner as the rule.
2. **Organizer picks each holder after the end** (chosen). The organizer knows who already had a ticket and who
   declined; the site records and shows it. Later the same day the owner added a fallback from approach 1: when the
   organizer has not picked within 7 days, Grindin fills the empty tickets by the final places, skipping players who
   already hold a Road ticket on Grindin. The organizer's own picks always stay, and they can change the result.
3. **Reuse the `euro` module's events and tickets.** Rejected: the owner wants the two apart, and the `euro` chain
   needs roles and approvals.

## What gets built

### Module

- `road` in `Features::NAMES` and `config/features.yml`: `shared: false` (off on the real site), `test: true`,
  `staging: true`. Name on Admin → Modules: "Road to Euro" (en/pt/es).
- Every route of the public page sits inside `constraints(Features.constraint(:road))`; links to it are wrapped in
  `Features.on?(:road)`. Every addition below (fields, holders card, notices, dashboard cards, the ticket mark, the
  event page card, the organizer stat) shows only while the module is on; their routes sit inside the same
  constraint, and the jobs do nothing while it is off. `test/integration/launch_phase_test.rb` keeps passing (the
  module is off in the launch set).

### Data

- `events.road_ticket_count` integer, null = not a qualifier. Valid: blank, or a whole number 1..999 (999 is only a
  guard against typos, not a limit). Allowed only on a multiplayer `Tournament` (a league or a 1v1 tournament is
  refused).
- `events.road_excluded` boolean, default false, not null: a site admin took the tournament off the Road.
- `events.road_due_at` datetime: when Grindin gives the empty tickets (set once, the first time a qualifier is seen
  finished with a ticket still empty: that moment + 7 days).
- `events.road_notified_at` datetime: when the organizers were first told about this qualifier's tickets (either
  notice), so no notice is sent twice.
- `events.road_auto_given_at` datetime: when Grindin gave tickets; set once, so it never gives again for that event.
- Table `road_tickets`: `event_id` (fk, cascade), `event_participant_id` (fk, cascade), `number` (1..N, the ticket's
  order), `given_by_id` (fk users, nullify; null on a row Grindin gave), timestamps. Unique `[event_id, number]` and
  `[event_id, event_participant_id]` (one ticket per player per event). Model `RoadTicket`.
- Lowering the count below the tickets already given is refused (the organizer takes holders out first).
- A player may hold tickets from several events when an organizer gives them: the site does not stop it. Only the
  automatic pick passes over players who already hold one.
- "The event's organizers" below = the organizer account that owns the event (`event_organizer.user`) and the
  event's staff with the `organizer` role: the people who may open its Settings.

### Organizer side

- **Tournament form** (New and Settings, `organizer/tournaments/_form`): a new section "Road to the cEDH European
  Championship" with a checkbox "This tournament gives tickets" and, shown when ticked, "Tickets" (number). Unticked
  saves the count as null. Only for multiplayer tournaments, only while the module is on. `road_ticket_count` is added
  to `Tournament::SETTINGS_ATTRIBUTES`. A tournament taken off by an admin shows a short note instead of the fields.
- **Ticket holders card** on the Settings tab (organizer role, as Settings itself, anchor `#road-tickets`), under the
  form, only for a qualifier that is finished: one row per ticket ("Ticket 1", "Ticket 2", …), each a select of the
  event's players in final-standings order ("3rd · Name"), blank = "Not given yet"; under them the line the public
  page will show ("Won by X · the tickets went to Y (2nd) and Z (3rd)"); Save. `PATCH
  /organizer/tournaments/:id/road_tickets` (`Organizer::RoadTicketsController`), through a service
  `Road::Tickets::Save` (replaces the event's rows in one transaction under the event's row lock, refuses the same
  player twice and a player not in the event, audited `road_tickets_saved` with the holders' participant ids). Before
  the end the card says the holders are picked once the tournament is over.
- The card's help text gives the deadline ("by Wednesday 23 Dec") and the rule: if nobody picks by then, Grindin
  gives them by the final standings and passes over players who already hold a ticket, followed by a small note with
  an "i" mark: "This only happens for tournaments played on Grindin Station; the others are filled in by hand."
  After Grindin gave tickets, a gold box replaces the help: "Given by Grindin on 23 Dec. Nobody picked in time, so the
  tickets went by the final standings. Rui Costa (1st) already had a ticket and was passed over. You can change and
  save."
- A reopened tournament keeps its holders; the card comes back when it finishes again.
- **A qualifier never finished on the site** (run elsewhere, abandoned, forgotten; builder's call, 2026-12-16): the
  holders card also opens once the tournament's start date has passed. The select lists every enrolled player (not
  the waiting list): those with a final place first, in place order ("3rd · Name"), then the others by name; the
  place shows only when known.

### Notice when a qualifier ends (owner, 2026-12-16)

- **At the finish**: `FinishTournamentJob` calls `Road::Due.start(event)`. For a qualifier (count set, not taken
  off, module on) with a ticket still empty and `road_due_at` blank, it sets `road_due_at` (now + 7 days) and, unless
  already told, `road_notified_at`, and sends each of the event's organizers a bell notice, kind `road_tickets_due`:
  "Lisbon cEDH Open ended and gives 2 tickets to the Euro. Choose who gets them by 23 Dec." It opens the holders card
  (`#road-tickets`). A qualifier finished with every ticket given gets nothing.
- **On the Organizer dashboard** (`organizer/dashboard/show`), between the head (`[data-dashboard-head]`) and the
  notes bar: one gold card per qualifier of the viewer's that still has an empty ticket (`Road::Due.for(user)`,
  events the viewer owns or staffs as organizer, not taken off), oldest deadline first. The card: the logo, the
  eyebrow "Road to the cEDH European Championship", the bold line "Lisbon cEDH Open ended. Choose who gets the 2
  Euro tickets.", the line "You have until Wednesday 23 Dec. If you do not choose, Grindin gives them by the final
  standings and passes over players who already hold a ticket.", the small "i" note (only tournaments played on
  Grindin Station), a box with the days left ("7 days"; whole days rounded up, never under 1) and the gold button
  "Choose now →" to `#road-tickets`. It has no X: it leaves only when every ticket has a holder. After Grindin gave
  tickets and one is still empty (too few players to pass down to), the card stays without the days box and says
  how many are still empty. Glass card with a 5 px gold edge on its left (mock `.rd-due`); on a phone the logo, the
  texts and the days box in a grid and the button across the card.
- **A qualifier not finished on the site**: from the day after its last day (`end_time`, else `start_time`; never
  for a date TBA) it gets an amber card instead ("Paris Commander Cup is over. Say who took the 2 Euro tickets.",
  "This tournament was not played on Grindin Station, so Grindin does not know its standings and there is no
  automatic pick: the tickets are filled in by hand.", a box "by hand" with a pencil, the button "Fill in now →") and
  one bell notice, kind `road_tickets_by_hand`, sent by the hourly job below. If it is later finished on the site, it
  switches to the gold card with its 7 days.
- The Road notices are not Needs you alerts (`OrganizerAlerts` kinds unchanged), so nothing shows twice; the card is
  read from the events themselves, not from notifications. A new notification group `road` (`NOTIFICATION_GROUPS`)
  whose tile holds the logo (`.notif-ic-road`), for the three Road kinds.

### Automatic pick after 7 days (owner, 2026-12-16)

- `Road::AutoGiveJob`, every hour (`config/recurring.yml`), `limits_concurrency to: 1`; does nothing while the module
  is off. Each run:
  1. Finished qualifiers with an empty ticket and no `road_due_at` (for example marked as a qualifier after the end):
     `Road::Due.start` (sets the deadline, sends the notice).
  2. Qualifiers not finished on the site whose last day has passed, with an empty ticket and no `road_notified_at`:
     the `road_tickets_by_hand` notice.
  3. Finished qualifiers, not taken off, `road_due_at` passed, `road_auto_given_at` blank, a ticket still empty:
     `Road::Tickets::AutoGive`, one event at a time under its row lock.
- `Road::Tickets::AutoGive` fills only the empty ticket numbers, in order, with the event's players by final place
  (1st first; players without a final place, the waiting list included, never), passing over a player who already
  holds a ticket of this event and a player whose account holds a ticket of another Road event not taken off
  (guests have no account and are never passed over for that). The organizer's own picks stay. It sets
  `road_auto_given_at` even when it could not fill every ticket, writes `given_by_id` null, audits
  `road_tickets_auto_given` (no actor; the holders' participant ids and those passed over), and sends each of the
  event's organizers a bell notice, kind `road_tickets_auto_given`: "Nobody chose in time: Grindin gave the 2
  tickets of Lisbon cEDH Open to Ana Lopes (2nd) and Marta Reis (3rd). Rui Costa already had a ticket." It opens the
  holders card, where the organizer can still change them.
- `Road::Tickets::Save` takes the same row lock, so an organizer saving at the moment the job runs never ends with a
  player holding two tickets of one event.

### Public page

- `/road-to-euro` (`RoadController#show`, `allow_unauthenticated_access`, layout `public`), in the sitemap while on.
- **Top bar (owner's option A, 2026-12-16)**: the bar is full (`test/system/topbar_tablet_menu_test.rb`: with every
  module on it needs about 1270 px of 1280). With `road` on and `euro` off, the bar has a plain "Road to Euro" link
  (sprite icon `ticket`, added to `icons.svg`) where the Euro link would be. With both on, the bar shows one entry
  "Euro" (trophy icon) in that place: on computers (from 1280 px) a small glass menu under it on hover, focus or tap
  with "cEDH European Championship" and "Road to Euro"; in the drawer (phones and below 1280 px) the two links are
  listed as two ordinary lines. The entry is marked as the open page on /euro, /euro/news/… and
  /road-to-euro. With only `euro` on, nothing changes. The tablet test keeps passing with every module on.
- **Head (owner, 2026-12-16)**: the championship's logo large on the left (290 px wide on a computer, the logo file
  below). On its right the title "Road to the cEDH European Championship", under it a gold pill with the ticket mark
  "Tickets available on Grindin Station for the Euro", then the four figures under them. On a phone one column: the
  logo 190 px, centred, then the title, the pill and the figures centred. No dates, no lead, no link in the head.
- **The logo floats (owner's option C, 2026-12-16)**: it rises 12 px and comes back over 4.5 s (ease in and out),
  a soft shadow under it shrinks and fades as it rises, a gold glow behind it brightens and dims on the same beat,
  and a light sweep crosses the logo (masked to its shape) every 6.5 s. With reduced motion it stands still. Only
  the head's logo moves; the small marks elsewhere never do.
- Figures: qualifier events (with "N still to play"), tickets (with "in N tournaments"), tickets given (with "N still
  to give"), players qualified (distinct people). The small labels over the numbers line up at their foot, one line
  or two.
- Tabs `?tab=events|qualified` with their counts (phones: `shared/_tabs_drawer`, as /euro). Country filter
  `?country=` on both: events by the event's country, players by the player's country.
- **Events**: Upcoming · Played (`?show=played`). Listed: visible (`Tournament.visible`), multiplayer, with a count,
  not `road_excluded`. Upcoming = not finished and its date today or later (or date TBA), soonest first, TBA last;
  Played = finished, or its date has passed, newest first (a past one not finished shows no winner until it is).
  Every row has the event's banner faint behind it (`ticket_banner`, fading towards the text).
  - Upcoming row: name (link to the tournament), the line "date · city · organizer · registered/cap", the flag, and at
    the right "N tickets".
  - Played row: name and the line "date · city · organizer · N players", then "Won by X" with the winner's commander
    art (two halves for partners) and the commander's name under it; at the right only the ticket count, with an
    amber "N still to give" while a ticket is empty, and a Metagame button to the tournament's Metagame tab
    (`/t/:slug/metagame`, finished tournaments only). The holders are not listed in the row: they are on the
    Qualified tab and in Latest qualified.
- Beside the events (under them on a phone), three glass cards:
  - **Champion commanders** (`[data-road-champions]`, owner): the commanders that won the played qualifiers listed
    (final place 1; partners in either order are one row; the names the tournament's Metagame tab reads, art from
    `CommanderArt`), each with its art, name, "N wins · X%" (share of the qualifiers won with a known commander) and a
    thin gold bar of that share; most wins first.
  - **Latest qualified**: the five latest holders (flag, name, "Ticket won at <event>", place).
  - **How it works**: three short paragraphs: the organizer marks the tournament and how many tickets; when it ends
    the organizer chooses who took each ticket (if the winner already had one it passes on, and the page says so);
    if nobody chooses within 7 days Grindin gives them by the final standings, only for tournaments played on
    Grindin Station.
- **Qualified**: one row per given ticket: player (name always; @handle and link only for a public profile, as
  /euro), the player's country flag, event, place, the event's date. Newest event first, 50 a page.
- **Flags** (owner): the flag alone, no circle or ring around it, everywhere on the page.
- A site admin sees "Take off the Road" on each event row (`PATCH /admin/road/events/:id`, `Admin::RoadEventsController`,
  `to=out|in`, audited `road_event_excluded` / `road_event_included`) and a "Taken off" list at the foot to bring one
  back. Non-admins get 404. A tournament taken off counts nowhere on the page (events, qualified players, figures,
  champions); its holders stay stored and come back if an admin puts it back; while it is off the organizer sees a
  note instead of the ticket fields and the holders card, gets no dashboard card and no notice, and the automatic
  pick skips it (builder's call, 2026-12-16).
- Look: the /euro page's glass (figures row, glass cards, tables); no page scrolls sideways at 390 and 360 px; texts
  en/pt/es with parity.

### Elsewhere on the site

- **Event tickets (owner's option B)**: on `shared/_event_ticket` (events grid, my events, landing, circuits), a
  qualifier's foot shows the logo (32 px) and "×N" right after the date, inside the date's span
  (`[data-ticket-date]`); nothing else in the ticket moves, and the date is never cut at 360 px. Phones the same.
  The list rows and the featured boxes are unchanged (builder's call).
- **The tournament's own page** (owner's option 9): a glass card at the top of the side column of `/t/:slug`
  (`[data-road-event]`): the logo, the eyebrow "Qualifier · cEDH European Championship", then before the end "This
  tournament gives N tickets to the Euro" and "When the tournament ends, the organizer says who gets each ticket.";
  after the end "Gave N tickets to the Euro", "Won by X · the tickets went to:" and one chip per holder (ticket mark,
  name, place); "N still to give" while a ticket is empty; a link "See the Road to Euro →". On a phone the logo 56 px.
- **The organizer's page** (`/o/:handle`, owner's option B): when the organizer has a qualifier listed on the Road,
  a stat first in `[data-organizer-stats]`: the logo and "×N" (their tickets), under it "N given · N still to give"
  (the second amber, hidden when none). On a phone it takes its own row under the other figures, which wrap
  (nothing runs off the screen).

### The logo file (owner, 2026-12-16)

- The owner wants the championship's logo "mesmo crispy". The copies on the computer are 377 × 400 px
  (`db/euro_defaults/logo.png`, `partner-cedh-euro.png`), too small for 290 px on a sharp screen. The official site
  (www.cedheurope.com) serves the original at 3200 × 3392 px (WebP, 346 KB); it is downloaded only with the owner's
  yes.
- From it: `app/assets/images/road/cedh-euro-logo.webp`, 900 px wide (three times the head's 290 px), transparency
  kept; every Road logo uses this one file (head, ticket mark, bell tile, dashboard cards, event page card, organizer
  stat) with its width and height set. The `euro` module's own logo is not touched.

## Constraints

- Rails 8, Tailwind 4, Herb, i18n en/pt/es parity, TDD, monochrome + gold #e9d58c (amber for "still to give" and the
  by-hand card), no emoji.
- New audit actions (`road_tickets_saved`, `road_tickets_auto_given`, `road_event_excluded`, `road_event_included`)
  go in `AuditEvent::ACTIONS` and `test/models/audit_event_test.rb`; new notification kinds (`road_tickets_due`,
  `road_tickets_by_hand`, `road_tickets_auto_given`) get the `road` group (the helper test checks every kind).
- Layout-only rule for existing pages: each page gains its addition but nothing else in it moves.

## Left to the builder

- Class and partial names beyond those above, CSS class prefix (`.rd-*`), the exact texts in en/es (the Portuguese
  ones follow the mockups).
- The empty states ("No qualifier yet").

## Later (not in this work)

- A bell notice to a player who gets a ticket.
- Seasons: once a second championship comes, the page needs a season or a start date.
- The Euro ideas parked by the owner on 2026-12-11 (ticket on the profile, a player who cannot go, pass-down after
  the event, LCQ).
