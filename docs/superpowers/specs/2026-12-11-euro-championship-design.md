# cEDH European Championship module: design

Date: 2026-12-11. Status: approved by the owner in chat on 2026-12-11 (the points under "For the owner to confirm" included).

Mockups (local only, never committed): `public/zz-euro.html` (public page) and `public/zz-euro-staff.html`
(Eurostaff and Admin Euro, with a "Ver como" switch between the four views). They are the visual reference for
every screen named here; where this text and a mockup disagree, this text wins.

## Intent

The cEDH European Championship is a circuit of qualifying tournaments across Europe that ends in one Final (the
sample data: Rome, 3–4 June 2028, 400 seats). Today it is run by hand: who organizes where, how many tickets each
event gives, who won them and who paid. The module puts that inside Grindin Station so that:

- the public has one page for the championship: the Final, the events, who is qualified, the news;
- the organizers work in one backstage ("Eurostaff") where every request has an owner, a date and a written reason;
- the Final's organizer always knows how many of the seats are promised, won, approved and paid.

It is also a reason for organizers across Europe to run their events on Grindin Station.

## Goals

1. A module of its own (`euro`), switched like the others, with a tab in the top bar.
2. Four roles: site admin, Final TO, country TO, regional TO, in one chain of approval.
3. Events enter the circuit only through that chain; tickets flow down the same chain and can never exceed the seats.
4. The organizer of a tournament says who won its tickets; the Final TO only approves and marks paid.
5. Every answer between organizers can carry a note; sending back or declining requires a written reason.
6. Each organizer sees first what is waiting for them and since when, oldest first.
7. A public page with real data: Overview, About the event, Qualified players, Metagame, Organizers, news.

## Non-goals (this round)

- **Events on other platforms (TopDeck import).** Left out by the owner on 2026-12-11: every circuit event is a
  Grindin Station tournament. No "platform" field, no import switch, no "results imported" state.
- Paying through the site. "Paid" is a mark the Final TO sets.
- More than one championship at a time, or an archive of past seasons.
- Running the Final itself: it is an ordinary Grindin tournament, created when the time comes.
- A "Representative" role (dropped 2026-12-11: in practice it is the country TO).

## Anti-goals

- A ticket count that does not add up (more tickets given than seats, a player holding two tickets).
- An organizer seeing or changing another country's requests.
- A request refused or sent back with no reason on record.
- Anything of the module visible while its switch is off.
- Payment state shown to the public.

## Constraints

- Site rules that apply: one switch per module (`Features`), routes inside `constraints(Features.constraint(:euro))`,
  links wrapped in `Features.on?(:euro)`; en/pt/es key for key; states are plain coloured words, never pills; site
  branding stays monochrome (the championship's logo and banner are the only colour); player confirmations under the
  bell, errors and organizer/admin notices as banners; CSP enforced; the privacy page stays true to the code.
- Every write is audited (`Audit.record`) and every request that changes hands sends a bell notice.
- Tickets are as sensitive as the waiting list: every rule below has tests, including the refusals.
- On in test and staging, off on the real site until the owner's word.

## Approaches

**A. Build on Circuits** (a circuit flagged "European", `circuit_requests` for the events). Reuses a lot, but
circuits belong to one organizer, have one level of approval, no tickets, no notes, and the circuits module is off
on the real site. Every rule of this module would be an exception inside circuit code.

**B. A module of its own, reusing the site's pieces** (chosen). Own tables (`euro_*`), own controllers, own switch.
It reuses what is generic: `Features`, `SiteSetting`, `Audit`, `Notify`, Active Storage, the admin area, `Metagame`
queries for commander art, organizer pages. The approval chain is written once, for this module.

**C. A general "approval chain" engine** usable by circuits and leagues too. Nobody asked for it; it would delay
the module and touch working code.

B is the owner's stated wish ("tem o seu próprio módulo") and keeps existing modules untouched.

## Roles and access

| Role | Who | How they get it |
|---|---|---|
| Site admin | `users.admin` (today: the owner's player account) | Existing rake task only |
| Final TO | One or more accounts | Site admin, in Admin Euro → Roles |
| Country TO | An organizer account, one country | Final TO (if allowed) or site admin |
| Regional TO | An organizer account, under one country TO | That country TO (if allowed), Final TO or site admin |

- A country TO or regional TO must have an `EventOrganizer` (they run tournaments). A Final TO need not.
- One country has at most one country TO. A regional TO belongs to exactly one country TO and has a free-text region.
- An account may hold more than one role (e.g. Final TO and country TO of Portugal). *My call:* Eurostaff opens on
  the highest role and shows a small "Acting as" switch; the choice is kept in the session.
- A site admin can open Eurostaff and do everything the Final TO does, without holding the role.
- Removing a role keeps its history (events, tickets, messages); pending requests it held move to the level above.

**Entries.** The viewer's menu (under the picture) gets two lines, each with the championship logo, after
Organizer mode: **Eurostaff** (anyone with a role, and site admins; opens the view of their own role) and
**Admin Euro** (site admins only). Admin Euro is also a tab of the existing admin area.

**Permission switches** (Admin Euro → Module and permissions; `site_settings` keys `euro.<name>`, all default on
except the seats one):

| Key | Off means |
|---|---|
| `tos_submit_events` | Only the Final TO adds events |
| `country_tos_add_regionals` | Only the Final TO and site admins add regional TOs |
| `tos_ask_tickets` | Tickets only come from above |
| `final_to_changes_seats` (default off) | Only a site admin changes the Final's seats |
| `final_to_manages_roles` | Only a site admin gives roles |
| `final_to_publishes_news` | Only a site admin publishes articles |
| `final_to_edits_page` | Only a site admin edits the public page |

A site admin is never limited by these.

## Events in the circuit

Only a visible multiplayer **Tournament** of the TO's own organizer account can be submitted, once.

```
regional TO submits ──► with_country ──► country TO sends on ──► with_final ──► accepted
country TO submits  ───────────────────────────────────────────► with_final ──► accepted
                             │ send back (reason)                    │ send back / decline (reason)
                             ▼                                       ▼
                         sent_back  ◄────────────────────────────  sent_back / declined
```

- A submission carries the tickets asked for and an optional note. A tournament has at most one live request;
  after a decline or a withdrawal it may be submitted again as a new request (the old one stays in the history).
  A request sent back sits in its submitter's waiting list ("to fix") until they answer or withdraw.
- **Send back** returns it to whoever submitted it, with a required reason; they may answer and send it again
  (it walks the chain again). **Decline** (Final TO only) closes it, with a required reason. The submitter may
  **withdraw** while it is not accepted.
- A regional TO never sends straight to the Final TO. *(My call; the owner's description is regional → country →
  Final.)*
- Accepting fixes the event's tickets (see below). An accepted event shows on the public page with its date, city,
  organizer and tickets. A canceled tournament leaves the circuit and frees its tickets not yet won.
- `state_since` records when the request reached its current holder: that is the "since when" of the waiting lists.

## Tickets

One number rules everything: the Final's **seats** (400 in the sample).

1. **Country pool.** The Final TO gives each country a number of tickets. Sum of pools ≤ seats.
2. **Regional share.** A country TO splits the pool between their own events and their regional TOs.
   Own events' tickets + regional shares ≤ pool.
3. **Event tickets.** An event's tickets come out of its organizer's share (regional TO) or the pool's remainder
   (country TO). Tickets of a TO's events ≤ their share.
4. **More tickets.** When the share is not enough, the TO asks the level above, with a required reason: regional
   → country TO, who gives from the pool, forwards to the Final TO, or declines with a reason; country TO → Final
   TO, who raises the pool or declines with a reason.
5. Lowering a pool or share below what is already committed under it is refused, with the number that blocks it.

Every change runs in one transaction that locks the championship row, so two people cannot both spend the last
ticket. *This pool-per-country model is my reading of "tickets by TO, tickets per country, the country TO shares
them among his regional TOs"; it is the decision that most shapes the module: see "For the owner to confirm".*

### Ticket rules in detail (added after a reviewer's read; my calls unless marked)

- **When tickets are spent.** A pending submission reserves nothing. Tickets are spent when the Final TO accepts.
  The country TO may change the number when sending on, and the Final TO when accepting (with a note). If the
  organizer's share has no room for that number, accepting is refused with the number that is missing.
- **After acceptance** an event's tickets go up only through a more-tickets request, and down only by the Final TO,
  never below the tickets already given.
- **More-tickets requests** belong to one accepted event. States: `with_country`, `with_final`, `granted`,
  `declined`, `withdrawn`. Whoever grants may give fewer than asked (with a note). A country TO granting takes from
  the pool's free part and raises the regional share and the event together. The Final TO granting raises the
  country pool, the regional share (if any) and the event together, in one step.
- **Which pool.** An event draws from the pool of its TO's country, even when the tournament is held elsewhere.
- **Seats** cannot be lowered below the sum of the country pools.
- **Unused tickets.** A canceled event gives back every ticket not yet given. After giving fewer than N, the
  organizer may "Close the tickets" of the event: the rest returns to their share. "Tickets still to win" on the
  public page = seats − approved tickets.
- **One ticket per player** counts tickets that are given or approved; a ticket sent back no longer counts (the
  unique index is partial). Guests are separate players in each event, so the rule cannot catch the same guest
  twice: the Final TO sees the names when approving.
- **Removing a role** is refused while it still has accepted events not finished, tickets to give, or (country TO)
  active regional TOs: those are moved or closed first. Requests are held by a *level* (the country's TO, the Final
  TO), not by a person, so changing who the Final TO is moves nothing.
- **`tos_submit_events` off.** The Final TO adds a tournament on behalf of one TO (picked from the list); the pool
  and the giving of tickets stay with that TO.
- **Finished tournaments** can be submitted too (results already there); the tickets are given after acceptance.
- **A switch turned off** stops new requests of that kind; requests already on their way are still answered.

## Winning a ticket, approval, payment

- When a circuit tournament is **finished**, its organizing TO (regional or country) opens "Give the tickets": the
  final standings, with the first N players who do not already hold a ticket pre-ticked (N = the event's tickets).
  They may tick other players instead (a winner who declines, who is already qualified), never more than N.
- A player holds at most one ticket in the championship. Guests (players without an account) can hold one; they show
  by name, without a profile.
- A given ticket is **to approve**. The Final TO **approves** it (or sends it back with a reason, which frees it for
  the organizer to give again). The Final TO never picks or passes a ticket to another player.
- An approved ticket is **not paid** until the Final TO marks it **paid** (Undo paid exists). Marking paid notifies
  the organizing TO and, for a regional TO's event, the country TO.
- *My calls:* the player gets a bell notice when their ticket is approved; a player is listed publicly from approval
  on; payment state is never public.
- A tournament reopened after tickets were given keeps them; the organizer is warned on the Give the tickets page.

## A qualified player who cannot go (owner, 2026-12-11)

The Final TO never takes a ticket back on their own. It is a request that climbs the same chain as everything
else, started by the TO who organized the tournament: regional TO → country TO → Final TO (a country TO's own event
goes straight to the Final TO). The request names the player, carries a required reason, and asks for one of two
things:

- **Replace** (the usual case): the ticket stays with the tournament and goes to another player of that
  tournament's final standings, picked by the organizing TO (the next one without a ticket is suggested).
- **Release**: nobody replaces them; the ticket returns to the free seats.

The country TO sends it on or sends it back with a reason; the Final TO accepts or declines with a reason. On
acceptance the old ticket is closed (kept in the history as replaced / released), and for a replacement the new
player's ticket is created already approved, **not paid** *(my call: the money of the old ticket is settled outside
the site)*; the new player and the organizing TO are told by bell, and the public list changes at once. While a
request is open, that ticket cannot be marked paid or unpaid. It shows in the waiting lists like any other request.

Data: `euro_ticket_changes` (ticket, kind replace / release, new player, role, state, state_since, decided_by) with
the usual thread of notes.

## Notes between organizers

Every request (event submission, more-tickets request, a ticket sent back) has a thread: who wrote, in which role,
when, and what was decided with it. A note is optional on accept / send on / give, and **required (10+ characters,
1000 at most) on send back, decline and on asking for more tickets**. Notes are only visible to the roles in that
request's chain and to site admins.

## What is waiting

The top of each Eurostaff Overview, oldest first, each line opening the place it is dealt with:

- **Regional TO:** their requests waiting above (events, more tickets), with the holder and the date; tickets to give
  in their finished events.
- **Country TO:** requests from their regional TOs waiting for them; their own requests waiting for the Final TO;
  tickets to give.
- **Final TO:** events to accept, more-tickets requests, tickets to approve, tickets not paid.
- **Site admin (Admin overview):** everything waiting in the whole circuit, with who holds it.

The sidebar shows a count per section. Each new item also sends a bell notice (group `euro`).

## Screens

**Public page `/euro`** (`zz-euro.html`): banner with the animated logo, city and dates; the figures (seats,
qualified, tickets still to win, events); tabs:

- **Overview:** next events, latest 10 qualified, the five most played commanders among qualified players, qualified
  by country, latest news.
- **About the event:** how to qualify (three steps), the Final (dates, venue, address, map, schedule by day).
- **Qualified players:** searchable list (name, @handle, country, event, commander). The name always shows,
  as in public standings; the @handle and the link only for a public profile; a removed account reads "Removed
  player". *(My call.)*
- **Metagame:** commanders of the qualified players, from their entry in the event that qualified them.
- **Organizers:** every TO with at least one accepted event: events played and to come, tickets, qualified players,
  next event; "View profile" when the organizers module is on.
- **News:** article pages at `/euro/news/:slug`.

Faint photo frames behind the page (uploaded pictures of past editions; none uploaded = none shown).

**Eurostaff `/eurostaff`** (`zz-euro-staff.html`): Overview (waiting list, figures), Events, Tickets, Qualified
players, Articles, Public page, Team; a regional TO has one page (waiting, figures, submit, my events with threads).

**Admin Euro `/admin/euro`**: Admin overview (waiting everywhere, figures, the Final, permissions summary, country by
country, latest activity), Module and permissions, Roles, Activity (the module's audit rows, searchable).

Phones are not drawn in the mockups. *My call:* same content in one column, the sidebar as the site's tabs drawer,
tables with the "+" detail row the admin area already uses.

## Data

All tables are new, UUID keys, prefix `euro_`; no existing table changes.

| Table | Holds |
|---|---|
| `euro_championships` | The one championship: name, season, city, country, venue, address, lat/lng, starts/ends, seats, how-to-qualify and about text, schedule (jsonb). Attached: logo, banner, up to 9 background photos |
| `euro_roles` | user, role, country, region, event_organizer, parent role, tickets (regional share), added_by, removed_at |
| `euro_country_pools` | country, tickets |
| `euro_events` | event (one live request each), submitting role, country, tickets asked, tickets, state, state_since, decided_by |
| `euro_ticket_requests` | euro_event, role, amount, state, state_since, decided_by |
| `euro_tickets` | euro_event, player (one given or approved each), event_participant, given_by, state (given / approved / sent_back), approved_by/at, paid_at, paid_by |
| `euro_messages` | subject (polymorphic), author, role label, kind, body |
| `euro_articles` | title, slug, body, state (draft / published), published_at, author. Attached: cover |

Activity is the existing `audit_events` with `euro_*` actions. Permissions and the module switch are `site_settings`.

## Outside services

- **Map:** an OpenStreetMap embed for the venue (as in the mockup). It needs `frame-src https://www.openstreetmap.org`
  in the CSP and a line on the privacy page. *My call; the alternative with nothing external is an uploaded picture
  of the map with an "Open in maps" link.*
- Commander art: the existing Scryfall hotlink, already on the privacy page.

## Phases (each one goes to staging alone, after the owner sees it locally)

1. **Base.** Module switch and tab; championship record; roles; Admin Euro (permissions, roles); the two menu
   entries; Eurostaff shell with Team and Public page; public page with the Final's own data (Overview figures at
   zero, About complete).
2. **Events and their tickets.** Country pools and regional shares; submission, the chain, notes, waiting lists;
   events and Organizers tab on the public page. (Pools come here, not later, because accepting an event spends
   tickets.)
3. **Winning tickets.** More-tickets requests, give / approve / paid; Qualified players, Metagame, country
   figures.
4. **News and oversight.** Articles; Activity; the full Admin overview.

## For the owner to confirm

These are calls I made where the conversation left a gap; each changes what gets built.

1. **Tickets as pools per country** (Final TO → country pool → regional share → event), as in "Tickets" above.
2. A regional TO's tournament: **the regional TO gives its tickets** (not the country TO).
3. A regional TO **cannot** send anything straight to the Final TO.
4. Two roles on one account: opens on the highest, with a switch.
5. "Qualified by country" on the public page counts the **player's** country (the event's when the player has none);
   Eurostaff's "tickets per country" counts the **event's** country.
6. Only the Final TO (and site admins) write articles.
7. The map is an OpenStreetMap embed (one more outside service on the privacy page).
8. The player is told by bell when their ticket is approved, and is listed publicly from then, paid or not.
9. *(Answered by the owner, 2026-12-11: see "A qualified player who cannot go".)*
10. On a replacement, the new player's ticket starts **not paid**, whatever the old one was (my call).

## Left to the builder

Names of CSS classes and partials, the exact wording of notices (in the three languages), pagination sizes, the
order of columns on phones, and how the mockups' CSS is ported into `application.css` (rules `.eu-*`, unlayered, at
the end, as the other modules do).
