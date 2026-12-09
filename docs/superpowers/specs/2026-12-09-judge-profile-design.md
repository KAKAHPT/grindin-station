# Judge profile: design

Date: 2026-12-09. Idea: Fábio Batista. Decisions: the owner, 2026-12-09.
Visual plan with mockups (owner only): https://claude.ai/artifact/34VHJ4LkojnTqt9F9mrp7h

## Why

Organizers need judges they can trust, and judges get no credit for the work they do on Grindin today. A judge can
already work an event (`event_staff` role `judge`: Judge Center, calls, penalties), but only when the organizer knows
their e-mail and adds them by hand, and nothing about that work shows anywhere afterwards. This adds:

1. a verified **Judge** badge, given only by a site admin after checking the person really is a judge;
2. a **judge view** on the profile that shows the judging the site already records;
3. events that **accept judges**: a verified judge applies with one button and the organizer accepts or declines.

Success: an organizer opening registrations can find and accept judges without leaving Grindin, and a judge's
profile shows their record in numbers they did not have to type.

## Goals

- Request → admin approval → badge, modelled on the organizer waiting list (`WaitlistSignup`, `/admin/organizers`).
- Judge view on `/p/:handle`, opt-in, numbers computed from existing data.
- "Accepting judges" on tournaments and leagues; applications decided in the event's Staff tab; an accepted
  application creates the `event_staff` row the rest of the site already understands.
- A head judge mark per event.

## Non-goals

- No new permissions: a judge or head judge on an event can do exactly what a `judge` can today.
- No public list or search of judges in phases 1–2.
- No ratings or reviews of judges by players. Organizer recommendations are phase 3 and need their own design.
- No per-player detail anywhere on the judge view (which player got which penalty).
- No checking of certification numbers against Judge Foundry or IJP automatically: the admin checks by hand.

## Anti-goals (a failure even if it works)

- A judge playing in an event they judge. **Never**, in tournaments and leagues, in either order, whoever does it
  (the player, the judge, the organizer adding by hand, an accepted application). Owner: "isso é impossível".
- An organizer able to make someone a verified judge. Only site admins give or take the badge.
- The judge view visible to anyone when the judge has not turned it on.

## Owner's decisions (2026-12-09)

- Both **certified** judges (Judge Foundry, IJP) and **community** judges are approved.
- The badge next to the name says only **Judge**. Certified (programme and level) or community shows inside the judge
  view.
- A judge never plays in the same event (above).
- The judge view shows only when the person turns on **Show my judge profile** on their account.
- The switch between the player and judge views is **option A**: a small glass "Player | Judge" switch in the
  top-left corner of the profile banner, only when the judge view is visible.
- The judge view shows **time on rulings** (total time in Judge Center calls), not time to the table.
- A **head judge** mark exists so "head judge" can be counted.

## Approaches considered

1. **Judge as a user flag plus a request table, applications as their own table (chosen).** A `judge_requests` table
   copies the organizer waiting-list flow the admin already uses; the approved state lives on the user
   (`users.judge_*` columns); event applications are a table that, on acceptance, writes the existing `event_staff`
   row. Reuses the Staff tab, `allow_roles`, Judge Center and notifications unchanged.
2. **Judge as a separate profile model (`JudgeProfile`).** Cleaner separation, but every check becomes a join for a
   handful of columns, and the profile page already loads the user. Not worth it for one-to-one data.
3. **Head judge as a new `event_staff` role.** Rejected: every `allow_roles :organizer, :judge` (many controllers)
   would need `:head_judge` added and kept in step forever. A boolean on the staff row gives the same count with no
   permission changes.

## Data

### `judge_requests` (phase 1)

| column | notes |
|---|---|
| `user_id` | requester, required |
| `kind` | `certified` / `community` |
| `programme` | `judge_foundry` / `ijp` / `other`; required when certified |
| `level` | string, e.g. "Level 2"; required when certified |
| `credential` | judge number or a link to the programme profile, ≤ 200; required when certified |
| `experience` | 30–1000 characters (same range as the organizer request) |
| `reference` | name and contact of someone who vouches, ≤ 200; required when community |
| `country` | ISO 2 (the profile's flag list) |
| `languages` | string, ≤ 100 |
| `accepted_conduct` | must be true |
| `approved_at`, `declined_at`, `decided_by_id`, `decline_reason` (≤ 300) | decision |

One pending request per user (partial unique index). A declined user may ask again 30 days after `declined_at`.

### On `users` (phase 1)

`judge_since` (datetime, nil = not a judge), `judge_kind`, `judge_country`, `judge_programme`, `judge_level`, `judge_verified_at`,
`judge_languages`, `judge_public` (boolean, default false: Show my judge profile), `judge_available` (boolean,
default true). Approving copies the request's answers here; revoking clears them (the request rows and event history
stay). Never in strong params of the account form except `judge_public` and `judge_available`.

### On `event_staff` (phase 1)

`head_judge` boolean, default false; at most one per event (partial unique index on `event_id` where true); only on a
`judge` row.

### On `events` (phase 2)

`accepting_judges` (boolean), `judges_wanted` (integer 1–20), `judge_note` (≤ 300), `judge_applications_close_at`
(datetime, optional). In `Tournament::SETTINGS_ATTRIBUTES` and the league settings, group "Judges".

### `judge_applications` (phase 2)

`event_id`, `user_id`, `message` (≤ 300, optional), `state` (`pending` / `accepted` / `declined` / `withdrawn`),
`decided_by_id`, `decided_at`. One live (pending or accepted) application per event and user.

### On `infractions` (phase 1, see calls below)

`given_by_user_id` (nullable), filled by `Organizer::InfractionsController` from now on. Older rows stay nil.

## The rule: a judge never plays in the same event

One check, used in every path, so it cannot be skipped:

- `EventParticipant` validation: refuses a participant whose player's user has an `event_staff` row with role
  `judge` on the same event.
- `EventStaff` validation: refuses a `judge` row (and the head judge mark) for a user whose player is an
  `EventParticipant` of the event, including dropped and waitlisted entries (a dropped player stays in the standings).
- Friendly refusals where the user acts: registration (tournament and league), the organizer's Add player, the Staff
  tab's add-by-e-mail, Apply as judge, Accept application. Each shows a plain message saying why.

Open for the builder: whether scorekeeper and caster rows get the same rule. Default: no (only `judge`), since the
owner's rule is about judges.

## Phase 1: the badge and the judge view

### Request

- `/account` gets a **Judge** card: not a judge → "I'm a judge" button opening the request form; pending → "Request
  sent on …"; declined → the reason and, after 30 days, the button again; judge → the two switches (Show my judge
  profile, Available for events), the programme and level with the verification date, and "Send a new request" to
  change level.
- Form fields as the table above; Certified · Community segment shows or hides the certified fields.
- Rate limit like the organizer request.

### Admin

- `/admin/judges` (new admin tab, `Admin::JudgesController`): Pending · Approved · Declined, search by name or e-mail,
  each row with every answer, a link to the profile, and how many events the person already worked on Grindin as
  `judge` staff.
- **Approve** sets the user's judge columns, audits `judge_approved`, sends a bell notification (`judge_approved`) and
  an e-mail (`JudgesMailer.approved`; production has SMTP, staging sends nothing). **Decline** with a reason, audits
  `judge_declined`, notifies (`judge_declined`). **Revoke** on an approved judge clears the columns, audits
  `judge_revoked`, notifies.
- New audit actions in `AuditEvent::ACTIONS`; new notification kinds need a group in
  `NotificationsHelper::NOTIFICATION_GROUPS` (a new `judge` group with its own tile, or the existing judge group if it
  fits).

### Badge

- A small "Judge" badge (gavel mark, no colour) after the name wherever the profile head shows: `/p/:handle`, and the
  Player path dialog head. Shown when `judge_since` is set, whether or not the judge view is public.

### Judge view on the profile

- Visible when `judge_since` is set **and** `judge_public` is true **and** `profile_visible_to?(viewer)`. The owner
  always sees their own (with a note when it is hidden from others).
- The switch (option A): a glass "Player | Judge" pill in the banner's top-left corner, `?view=judge`; with no banner
  the same pill sits at the top of the head. Absent when the judge view is not visible. Phones: same place.
- Player view: the profile exactly as today.
- Judge view, under the same head and badge:
  - figure band: Events, Head judge, Calls resolved, On rulings (owner, 2026-12-09: no Players figure);
  - type box: "Certified judge · Judge Foundry Level 2" (gold mark) or "Community judge" (grey mark), country,
    languages, available for events, "Verified <date>";
  - **Judge record** (as the mockup): average ruling, longest ruling, extra time given (tiles);
    **Penalties given** as four cards (owner's option A, 2026-12-09): a small tilted card in the penalty's colour
    (warning #e9d58c, game loss #f0a35e, match loss #e5735c with two cards, disqualification #d04a5a), the number
    large and the name under it, card tinted with its colour; title line "57 in all · last 12 months" (the 12-month
    note only while older penalties come from the audit); four in a row on a computer, two by two on a phone;
    results corrected, rounds closed, largest event; judging since, organizers count,
    countries and cities; formats and tournaments/leagues counts; events per month dots;
  - table of events: date, event (with organizer), role (Head judge / Judge, gold when head judge); newest first, 6 then Show all,
    like the player events table.
- Only events that are not draft or canceled count. An event counts once it started (swiss or play), not when it is
  only planned.

### Where each number comes from

| figure | source |
|---|---|
| Events, Head judge | `event_staff` role `judge` (+ `head_judge`) on started events |
| Largest event | enrolled participants of the biggest of those events (waitlist out) |
| On rulings, calls resolved, average, longest | `judge_calls` with `acknowledged_by_user_id` = the judge and `closed_at` set: `closed_at − acknowledged_at` |
| Extra time given | sum of `judge_calls.time_given` on those calls |
| Penalties by kind | phase 1–2: `audit_events` `infraction_added` by the judge (12 months only); phase 3: `infractions.given_by_user_id` |
| Results corrected, rounds closed | `audit_events` `result_corrected`, `round_closed` by the judge (12 months only) |
| Judging since, largest event, organizers, countries/cities, formats, per month | the events above |

The audit-based figures carry a small "last 12 months" note until phase 3 makes penalties permanent. Results
corrected and rounds closed stay 12-month figures (owner may decide to drop them).

### Head judge mark

- The Staff tab's judge rows get a "Head judge" toggle (organizer only). Setting it on one row clears it on the
  others. Shown as "Head judge" in the Staff list and the judge view.

### Module switch

- New module `judges` in `config/features.yml` (`shared: false`, `test: true`, `staging: true`) and Admin → Modules.
  Off: no Judge card on the account, no badge, no switch, `/admin/judges` still works for admins (so requests can be
  collected before launch is the builder's call; default: admin page on, everything public off).
- The never-plays rule is **not** behind the switch: it applies always.

## Phase 2: events accept judges

- Settings group "Judges" (tournament and league): Accepting judges, how many, note, applications close at.
- Public event page (`/t/:slug`) and league About: a "Looking for judges · 1 of 3" card with the note and **Apply as
  judge** (verified judges only; others see "Only verified judges can apply" and a link to the account's Judge card;
  signed-out see Sign in). After applying: "Application sent" with Withdraw. Hidden when full, closed, or the event
  started.
- Apply refuses a judge registered as a player in the event (the rule above), and an event that stopped accepting.
- Staff tab: "Judge applications" above the staff list: name, badge, type and level, events / head judge / on rulings,
  the message, link to the judge view (or to the profile when hidden), Accept · Decline. Accept creates the
  `event_staff` judge row (same path as add-by-e-mail, audited `staff_added`) and notifies; Decline notifies. A full
  event (accepted = wanted) closes the card.
- Notifications: `judge_application_received` (organizer), `judge_application_accepted` / `_declined` (judge).

## Phase 3: depth

- Organizer recommendations on the judge view (one sentence, after the event ends; own design first).
- `/events` filter "Accepting judges"; bell notice to available judges of the event's country when an event opens
  applications.

## Privacy

- The privacy page gets a Judges line: what the request stores, who sees it (admins), what the judge view shows and
  that it is off by default.
- The judge view never shows names of penalised players or the content of calls.

## Calls made after the builder check (Claude, 2026-12-09; the owner may change any)

1. **Shipping.** One plan per phase, one PR per phase, each through staging before the next. `infractions.given_by_user_id`
   moves into phase 1 (one column), so no penalty given from launch on is lost to the 12-month audit trim.
2. **Existing overlaps.** The never-plays check runs when a participant is created and when a staff row is created or
   becomes `judge` (or gets the head judge mark), not on every save, so a running event with an old overlap never
   breaks mid-round. A rake task lists existing overlaps (event, person) for the owner; nothing is deleted by itself.
3. **Applicant already on the staff.** Apply as judge is refused to anyone who already has a staff row on the event
   (any role), with a message; the organizer changes roles in the Staff tab as today.
4. **Which events count.** Every judge figure (calls, rulings, penalties, corrections, rounds) counts only events where
   the person has a `judge` staff row, so the figures match the Events count and the table. Work done as organizer,
   scorekeeper or caster does not count.
5. **Penalties.** Bars by penalty (warning, game loss, match loss, disqualification), as the mockup. An
   `infraction_removed` takes it off the count. From phase 1 on, read from `infractions.given_by_user_id`; older
   penalties from the audit within its 12 months.
6. **Ruling time.** Per call: `closed_at − acknowledged_at` for calls closed by being resolved after being taken.
   Calls closed straight from open (both times equal) are left out; one call counts at most 60 minutes. A call moved
   to another judge (`assign!`) counts for the judge who resolved it.
7. **No Players figure** (owner, 2026-12-09): a sum of players across judged events says nothing about the judge.
8. **Results setting.** "Results on my profile" (`users.show_results`) does not touch the judge view; only
   "Show my judge profile" does.
9. **Country** in the type box: `users.judge_country`, copied from the request.
10. **Revoked badge.** Pending applications become withdrawn; staff rows stay (the organizer decides), and organizers of
    events not yet started get a bell notice. A declined new request (level change) keeps the existing badge.

## Left to the builder

- Exact copy in en/pt/es (`i18n_parity_test` keeps the three files key for key).
- Whether the badge also shows in standings or pairings (default: no, profile and path dialog only).
- Layout of the account Judge card and the admin rows, following `/admin/organizers` and the account page.
- Tests per the project's habits: model validations for the never-plays rule (both directions, dropped and
  waitlisted), controller tests for admin approve/decline/revoke and visibility of the judge view, a system test for
  the switch on a phone and a computer.
