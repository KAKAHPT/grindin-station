# Road to the cEDH European Championship Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A new module `road`: organizers mark cEDH tournaments as Euro qualifiers with a number of tickets, pick the
holders after the end (Grindin gives them by the final standings after 7 days when nobody picks), and a public page
`/road-to-euro` shows the qualifiers, the champion commanders and the qualified players.

**Architecture:** Columns on `events` plus a `road_tickets` table; services under `app/services/road/` (`Due`,
`Tickets::Save`, `Tickets::AutoGive`), one hourly job, one public query `Road::Board`. Every addition to an existing
page is one partial rendered behind `Features.on?(:road)` and the event being listed on the Road, so with the module
off (the real site) every page renders exactly as today.

**Tech Stack:** Rails 8, Solid Queue, Tailwind 4 (unlayered rules at the end of `app/assets/tailwind/application.css`),
Herb ERB, Minitest + Capybara/Selenium, i18n en/pt/es.

**Spec:** `docs/superpowers/specs/2026-12-16-road-to-euro-design.md` (read it whole; this plan argues from it).

## Global Constraints

- Owner: nothing existing may break; existing pages only gain their addition, nothing in them moves; phones above all.
- Every addition shows only while `Features.on?(:road)`; routes inside `constraints(Features.constraint(:road))`;
  jobs return at once while it is off. `config/features.yml`: `shared: false`, `test: true`, `staging: true`.
- Monochrome + gold #e9d58c; amber #fbbf24 for "still to give" and the by-hand card; no emoji; Sora + Manrope.
- i18n en/pt/es key for key (`test/i18n_parity_test.rb`); Portuguese texts follow the mockups (version 8).
- New audit actions in `AuditEvent::ACTIONS` and `test/models/audit_event_test.rb`: `road_tickets_saved`,
  `road_tickets_auto_given`, `road_event_excluded`, `road_event_included`.
- New notification kinds `road_tickets_due`, `road_tickets_by_hand`, `road_tickets_auto_given`, group `road`.
- 7 days to pick (`Road::PICK_DAYS = 7`); counts 1..999.
- One logo file for every Road logo: `app/assets/images/road/cedh-euro-logo.webp` (900 × 954, from the official
  file; copy of `/private/tmp/claude-501/s/718532991303/scratchpad/logo-out/cedh-euro-logo.webp`), always with
  `width`/`height` set.
- No page scrolls sideways at 390 and 360 px.
- Before each push: `bin/rubocop -f github <files>`, `bin/brakeman -q --no-pager`, `bundle exec herb analyze <file>`
  for every changed view, `bin/rails tailwindcss:build` after CSS. Commit by named paths only, never `zz_*`, `tmp/`,
  `public/zz-*`. Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- The mockups' CSS lives in `test/system/zz_road_shots_test.rb` (local, never committed): port the `.rd-*` rules
  from there instead of inventing new ones.

## Review Focus

- A draft or canceled qualifier whose date has passed: no dashboard card, no notice, no automatic pick, never on the
  page (Task 5 and 6 tests).
- A tournament reopened after Grindin gave its tickets and finished again: holders stay, no second notice, no second
  automatic pick (Task 5 test).
- The module switched off after notices were sent: no dashboard card, no ticket mark, no event card, no stat, the job
  does nothing, `/road-to-euro` is 404 (Task 6 and 9 tests).
- A guest holder (no account) and a winner with no commander: the page draws them (name without link or flag; "Won
  by X" without art) and the champions card skips the empty commander (Task 7 test).
- A judge or scorekeeper of the event: cannot open or save the holders card, gets no Road notice or card (Task 3 and
  6 tests).

---

### Task 1: Module, data and model rules

**Files:**
- Create: `db/migrate/<ts>_create_road_to_euro.rb`, `app/models/road_ticket.rb`, `app/models/road.rb`
- Modify: `app/models/features.rb`, `config/features.yml`, `app/models/event.rb`, `app/models/audit_event.rb`,
  `config/locales/{en,pt,es}.yml` (Admin → Modules name "Road to Euro"), `test/integration/launch_phase_test.rb`
  (`PAUSED` and `PAUSED_WITHOUT_RANKINGS` gain `road-to-euro|admin/road`)
- Test: `test/models/road_ticket_test.rb`, `test/models/event_road_test.rb`, `test/models/audit_event_test.rb`

**Interfaces:**
- Produces: `Road::PICK_DAYS = 7` (module `Road` in `app/models/road.rb`);
  `Event#road_qualifier?` (count present, multiplayer `Tournament`), `Event#road_listed?` (qualifier, not
  `road_excluded`, visible state: not draft, not canceled), `Event#road_tickets_left -> Integer` (count minus rows,
  never under 0), `Event#road_last_day -> Date|nil` (`(end_time || start_time).to_date`, nil when `date_tba`);
  `has_many :road_tickets, -> { order(:number) }, dependent: :delete_all` on `Event`; `RoadTicket` belongs_to
  `event`, `event_participant`, `given_by` (User, optional); `RoadTicket#given_by_grindin?` (`given_by_id.nil?`).

- [ ] **Step 1: Write failing tests**: `event_road_test.rb`: count 0 and 1000 invalid, 1 and 999 valid, blank = nil;
  a League or a 1v1 Tournament with a count is invalid (`errors[:road_ticket_count]`); lowering the count under the
  rows given is invalid (`:below_given`); `road_listed?` false for draft, canceled, excluded; `road_last_day` uses
  `end_time`, then `start_time`, nil for `date_tba`. `road_ticket_test.rb`: unique number per event, unique
  participant per event, number within 1..count. Add the four actions to `audit_event_test.rb`.
- [ ] **Step 2: Run**: `bin/rails test test/models/event_road_test.rb test/models/road_ticket_test.rb test/models/audit_event_test.rb` → FAIL (no column / constant).
- [ ] **Step 3: Migration**: `events` add `road_ticket_count` integer, `road_excluded` boolean default false null
  false, `road_due_at`, `road_notified_at`, `road_auto_given_at` datetime, `road_passed_over_ids` uuid array default `[]` null false (the
  participants the automatic pick passed over, named in its notice and in the holders card); partial index on `road_ticket_count`
  where not null. `create_table :road_tickets, id: :uuid`: `event` (uuid fk cascade), `event_participant` (uuid fk
  cascade), `number` integer null false, `given_by` (uuid fk users, on_delete nullify, null true), timestamps;
  unique `[event_id, number]`, unique `[event_id, event_participant_id]`. Add `road` to `Features::NAMES` and
  `config/features.yml` (`shared: false`, test and staging true) with a comment like the others. Model code as the
  interfaces say; audit actions added.
- [ ] **Step 4: Run** the same tests plus `bin/rails test test/integration/launch_phase_test.rb test/models/features_test.rb` → PASS.
- [ ] **Step 5: Commit** (`git add` the files above and `db/schema.rb`): "Road to Euro: module switch, data and model rules".

### Task 2: The tournament form section

**Files:**
- Create: `app/views/organizer/tournaments/_road_fields.html.erb`
- Modify: `app/views/organizer/tournaments/_form.html.erb` (render the partial after the Registration section, only
  `if Features.on?(:road)`), `app/models/tournament.rb` (`road_ticket_count` in `SETTINGS_ATTRIBUTES`),
  `app/controllers/organizer/tournaments_controller.rb` (`tournament_params` drops `road_ticket_count` while the
  module is off and for a 1v1 format), locales
- Test: `test/controllers/organizer/road_fields_test.rb`

**Interfaces:**
- Consumes: Task 1 columns and validations.
- Produces: form markup `section[data-road-fields]`, checkbox `input[data-road-gives]`, number
  `input[name="tournament[road_ticket_count]"]` (its row `hidden` while unticked, toggled by a new small
  `road_fields_controller.js`; unticking empties the number so the count saves as nil); excluded note
  `[data-road-excluded-note]`.

- [ ] **Step 1: Failing tests**: create with `road_ticket_count: 4` saves 4; update to blank saves nil; a 1v1
  tournament with a count saves nil; with `Features.settings = Features.launch` the form has no
  `[data-road-fields]` and a posted count is ignored; an excluded tournament shows `[data-road-excluded-note]` and no
  number field; the form for a non-qualifier renders every existing section as before (assert the five
  `h2.form-section` headings still in order).
- [ ] **Step 2: Run** `bin/rails test test/controllers/organizer/road_fields_test.rb` → FAIL.
- [ ] **Step 3: Implement** the partial (section title "Road to the cEDH European Championship", checkbox "This
  tournament gives tickets", number "Tickets", min 1 max 999), the controller filter, the JS controller registered
  in `app/javascript/controllers/index.js` if the app registers by hand (else by name).
- [ ] **Step 4: Run** the new test and `bin/rails test test/controllers/organizer/tournaments_controller_test.rb test/controllers/organizer/event_form_look_test.rb` → PASS.
- [ ] **Step 5: Commit**: "Road to Euro: the tournament form section".

### Task 3: Holders card and saving the holders

**Files:**
- Create: `app/services/road/tickets/save.rb`, `app/controllers/organizer/road_tickets_controller.rb`,
  `app/views/organizer/tournaments/_road_holders.html.erb`, `app/helpers/road_helper.rb`,
  `app/assets/images/road/cedh-euro-logo.webp`
- Modify: `config/routes.rb` (inside the organizer `resources :tournaments` member block:
  `patch :road_tickets, to: "road_tickets#update", constraints: Features.constraint(:road)`),
  `app/views/organizer/tournaments/edit.html.erb` (render the card under the settings card, `if
  Features.on?(:road) && @tournament.road_qualifier?`), locales
- Test: `test/services/road/tickets/save_test.rb`, `test/controllers/organizer/road_tickets_controller_test.rb`

**Interfaces:**
- Consumes: Task 1.
- Produces: `Road::Tickets::Save.call(event:, holders:, by:) -> Array<RoadTicket>`; `holders` = `{ "1" =>
  participant_id_or_blank, … }`; raises `Road::Tickets::Refused` with `reason` in `:twice | :not_in_event |
  :too_many | :not_open`; runs in `event.with_lock`; replaces the rows; audits `road_tickets_saved` (`holders:` the
  participant ids by number). `Road::Tickets.open?(event)` = finished, or `road_last_day` before today.
  `Road::Tickets.choices(event) -> Array<[label, id]>` (final place first in order "3rd · Name", then the others by
  name; enrolled only, never the waiting list). `RoadHelper#road_logo(size, **options)` (image_tag of the logo file,
  width = size, height = size × 954 / 900 rounded, `alt: ""`), `RoadHelper#road_deadline(event)` (the due date as
  "%A %-d %b" in the locale), `RoadHelper#road_holders_line(event)` ("Won by X · the tickets went to Y (2nd) and Z
  (3rd)").

- [ ] **Step 1: Failing tests**: Save: gives three tickets; refuses the same participant twice (`:twice`), a
  participant of another event (`:not_in_event`), a number above the count (`:too_many`), an event not open
  (`:not_open`); an empty value leaves that number empty; writes `given_by_id`; audits. Controller: the event's
  organizer saves and is sent back to `edit_organizer_tournament_path(anchor: "road-tickets")` with a bell notice;
  a judge and a scorekeeper of the event are refused (as the other organizer-only actions); another organizer 404;
  module off → 404. The edit page shows `[data-road-holders]` with one select per ticket only when open; before the
  end `[data-road-holders-later]`; the help shows the deadline when `road_due_at` is set and the "i" note
  (`[data-road-fine]`); after `road_auto_given_at` the gold box `[data-road-auto]` replaces the help.
- [ ] **Step 2: Run** both test files → FAIL.
- [ ] **Step 3: Implement** service, controller (`allow_roles :organizer`, `Tournament.staffed_by(current_user)`),
  partial (anchor `id="road-tickets"`, glass card like Settings, the mock's 5b/15d look), helper, logo file copied.
- [ ] **Step 4: Run** both files → PASS.
- [ ] **Step 5: Commit**: "Road to Euro: ticket holders card".

### Task 4: Notice at the finish

**Files:**
- Create: `app/services/road/due.rb`
- Modify: `app/jobs/tournaments/finish_tournament_job.rb` (one line at the end of `perform`:
  `Road::Due.start(tournament)`), `app/services/notify.rb` (`Notify.organizers(event, kind:, subject:)`: the
  owner's user and staff with role `organizer`), `app/helpers/notifications_helper.rb` (group `road` with the three
  kinds; `notification_icon` draws `road_logo(18)` in the tile for this group instead of a path; `road_` kinds go to
  `edit_organizer_tournament_path(event, anchor: "road-tickets")`; words `count`, `due`, `holders`, `passed` (the
  sentence "Rui Costa already had a ticket.", empty when none) for road kinds),
  `app/assets/tailwind/application.css` (`.notif-ic-road` from the mock), locales (`notifications.kinds.road_*`)
- Test: `test/services/road/due_test.rb`, `test/jobs/finish_road_notice_test.rb`, `test/helpers/notifications_helper_test.rb` (existing: every kind has a group)

**Interfaces:**
- Consumes: Task 1, `RoadHelper#road_logo` (Task 3).
- Produces: `Road::Due.start(event) -> Boolean` (true when it set `road_due_at`; sets `road_notified_at` and sends
  `road_tickets_due` to `Notify.organizers` only when `road_notified_at` was blank; no-op while the module is off,
  the event is not `road_listed?`, not finished, or has no ticket left); `Road::Due.days_left(event) -> Integer`
  (`((road_due_at - now) / 1.day).ceil`, at least 1).

- [ ] **Step 1: Failing tests**: finishing a qualifier with 2 empty tickets sets `road_due_at` to 7 days later
  (`travel_to`), notifies the owner and a staff organizer, not a judge; a second `start` sends nothing; a qualifier
  with every ticket given, a non-qualifier, an excluded one and the module off get nothing; the bell line reads the
  event, the count and the date and links to `#road-tickets`.
- [ ] **Step 2: Run** the test files → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** them plus `bin/rails test test/jobs test/helpers/notifications_helper_test.rb` → PASS.
- [ ] **Step 5: Commit**: "Road to Euro: notice when a qualifier ends".

### Task 5: Automatic pick after 7 days

**Files:**
- Create: `app/services/road/tickets/auto_give.rb`, `app/jobs/road/auto_give_job.rb`
- Modify: `config/recurring.yml` (production: `road_auto_give: class: Road::AutoGiveJob, schedule: every hour at
  minute 7`), `app/services/road/tickets/save.rb` only if a shared private helper is needed, locales
- Test: `test/services/road/tickets/auto_give_test.rb`, `test/jobs/road/auto_give_job_test.rb`

**Interfaces:**
- Consumes: `Road::Due.start`, `Notify.organizers`, Task 1 columns.
- Produces: `Road::Tickets::AutoGive.call(event) -> Array<RoadTicket>` (the rows it created) under
  `event.with_lock`; `Road::AutoGiveJob#perform` (`limits_concurrency to: 1, key: "road_auto_give"`), its three
  steps in the spec's order. A participant "holds elsewhere" when `players.user_id` is present and that user has a
  `RoadTicket` in another event with `road_excluded: false`. It stores the passed-over participants (better placed
  than the last automatic holder) in `road_passed_over_ids`.

- [ ] **Step 1: Failing tests**: with 8 finished players, 2 tickets, nobody picked, the 1st holding a ticket
  elsewhere: tickets go to 2nd and 3rd, `given_by_id` nil, `road_auto_given_at` set, `road_passed_over_ids` = [the 1st], audit with
  `passed_over` holding the 1st, a `road_tickets_auto_given` notice naming the 2nd and 3rd and the 1st as passed over; an organizer's own Ticket 1 stays and
  only Ticket 2 is filled; a ticket held in an excluded event does not pass a player over; a guest is never passed
  over for "elsewhere"; waiting list and players without a final place never get one; 1 eligible player and 2
  tickets → one filled, `road_auto_given_at` still set; a second call does nothing. Job: before `road_due_at`
  nothing; after it the pick runs once; a finished qualifier marked after the end gets `road_due_at` and the notice
  (step 1); a past qualifier not finished gets one `road_tickets_by_hand` notice, never twice (step 2); draft and
  canceled qualifiers get nothing; module off → nothing; reopened after the pick and finished again → no notice, no
  second pick (Review Focus).
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** both files → PASS.
- [ ] **Step 5: Commit**: "Road to Euro: Grindin gives the tickets after 7 days".

### Task 6: Dashboard cards

**Files:**
- Create: `app/views/organizer/dashboard/_road_due.html.erb`
- Modify: `app/services/road/due.rb` (`Road::Due.for(user) -> Array<Road::Due::Card>`), 
  `app/controllers/organizer/dashboard_controller.rb` (`@road_cards = Features.on?(:road) ? Road::Due.for(current_user) : []`),
  `app/views/organizer/dashboard/show.html.erb` (render the cards between the head and the notes bar, nothing when
  empty), `app/assets/tailwind/application.css` (`.rd-due*` from the mock, phone grid), locales
- Test: `test/controllers/organizer/dashboard_road_test.rb`, `test/system/organizer_dashboard_road_test.rb`

**Interfaces:**
- Consumes: `Road::Due.days_left`, `RoadHelper#road_logo`, `#road_deadline`.
- Produces: `Road::Due::Card = Data.define(:event, :kind, :left)` with `kind` in `:due` (finished, a deadline,
  not yet auto-given), `:left` (auto-given and still empty), `:by_hand` (not finished, `road_last_day` before
  today); only `road_listed?` events the user owns or staffs as `organizer`; oldest deadline first, then by-hand by
  date. Markup `section.rd-due[data-road-due=<kind>]`, button `a[data-road-due-go]`.

- [ ] **Step 1: Failing tests**: the owner sees a `:due` card with "7" days and the link to `#road-tickets`; a staff
  organizer sees it; a judge does not; an amber `[data-road-due=by_hand]` card for a past qualifier never finished;
  no card once every ticket has a holder; no card for draft, canceled, excluded, module off (Review Focus); the
  dashboard's other sections render unchanged (head, notes, events, circuits present, in order). System: at 1440,
  390 and 360 px the card fits (no sideways scroll, button inside the card), and the events table starts under it.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the two files plus `bin/rails test test/controllers/organizer/dashboard_test.rb test/system/organizer_dashboard_table_test.rb` → PASS.
- [ ] **Step 5: Commit**: "Road to Euro: dashboard cards".

### Task 7: The public page

**Files:**
- Create: `app/controllers/road_controller.rb`, `app/queries/road/board.rb`, `app/views/road/show.html.erb`,
  `app/views/road/_head.html.erb`, `_events.html.erb`, `_played_row.html.erb`, `_upcoming_row.html.erb`,
  `_aside.html.erb`, `_qualified.html.erb`, `app/controllers/admin/road_events_controller.rb`
- Modify: `config/routes.rb` (`get "/road-to-euro", to: "road#show", as: :road, constraints:
  Features.constraint(:road)`; `namespace :admin` `patch "road/events/:id", to: "road_events#update", as:
  :road_event` inside the same constraint), `app/controllers/sitemaps_controller.rb` (`road: :road_url`),
  `app/helpers/road_helper.rb` (row helpers), `app/assets/tailwind/application.css` (`.rd-*` page rules from the
  mock: head, rows with `--rd-art`, champions, flags without a ring; the head logo's option C animation from
  `scratchpad/mockups/road/logo-anim.html`: `rd-float`, `rd-shadow`, `rd-glow`, `rd-shine`, all off under
  `prefers-reduced-motion`), locales (`road.*`, `seo.road.*`)
- Test: `test/queries/road/board_test.rb`, `test/controllers/road_controller_test.rb`,
  `test/controllers/admin/road_events_controller_test.rb`, `test/system/road_page_test.rb`

**Interfaces:**
- Consumes: Task 1, `metagame_art`, `country_flag`, `ticket_banner`, `euro_figure`, `shared/_tabs_drawer`.
- Produces: `Road::Board.new(country: nil)`: `#figures -> {events:, to_play:, tickets:, in_events:, given:,
  to_give:, qualified:}`, `#upcoming`, `#played` (Event lists as the spec orders them, `road_listed?` only),
  `#champions -> Array<{names: Array<String>, wins:, share: Float}>` (winner's `commander_text` split on " / ",
  sorted, blank skipped), `#latest(5)`, `#qualified(page:) -> {rows:, total:}` (50 a page), `#excluded` (admins).
  `RoadController#show` params `tab` (`events|qualified`), `show` (`upcoming|played`), `country`, `page`.

- [ ] **Step 1: Failing tests**: Board: upcoming and played order (TBA last; past unfinished in Played without a
  winner), excluded and draft never counted, figures add up, champions merge partners in either order, latest five
  newest first, a guest holder listed without account. Controller: 200 for a visitor; tabs and filters; a winner with
  no commander shows "Won by" without art (Review Focus); admin sees `button[data-road-take-off]`, a visitor does not;
  the admin PATCH takes off and puts back (audited), non-admin 404; module off → 404 and no sitemap line. System
  (390, 360, 1440): head logo 290 px beside the text on a computer and 190 px over it on a phone, no sideways scroll,
  the flag has no ring (computed `box-shadow` and `border` none), the head logo's float wrapper has
  `animation-name` `rd-float` and nothing else on the page animates.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** (layout `public`, `allow_unauthenticated_access`, `.eu-page` wrapper and the mosaic
  background as the mock, `data-keep-place`).
- [ ] **Step 4: Run** the four files plus `bin/rails test test/controllers/sitemaps_controller_test.rb test/integration/launch_phase_test.rb` → PASS.
- [ ] **Step 5: Commit**: "Road to Euro: the public page".

### Task 8: The top bar entry (option A)

**Files:**
- Modify: `app/views/shared/_topbar.html.erb`, `app/assets/images/icons.svg` (symbol `ticket`, a 24 px line ticket
  drawn in the sprite's style), `app/assets/tailwind/application.css` (`.topbar-group`, `.topbar-sub`), locales
  (`topbar.road`, `topbar.euro_menu`)
- Test: `test/system/road_topbar_test.rb`, existing `test/system/topbar_tablet_menu_test.rb`

**Interfaces:**
- Produces: with `road` on and `euro` off a plain link `a[data-topbar-road]` to `road_path`; with both on one entry
  `div.topbar-group[data-topbar-euro-group]` whose label "Euro" opens `.topbar-sub` (hover, focus-within, or a tap
  that toggles `data-open`) from 1280 px with `a[data-topbar-euro]` and `a[data-topbar-road]`; below 1280 px the two
  links are ordinary drawer lines; the group is `on` for /euro, /euro/… and /road-to-euro. With only `euro` on the
  bar's markup is the same as today.

- [ ] **Step 1: Failing tests**: the three combinations at 1440 and 390 px; the tablet test passes with every module
  on (no wrap at 1280).
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** both files plus `bin/rails test test/system/topbar_one_popup_test.rb test/system/viewer_menu_glass_test.rb` → PASS.
- [ ] **Step 5: Commit**: "Road to Euro: the top bar entry".

### Task 9: The mark elsewhere (ticket, event page, organizer page)

**Files:**
- Create: `app/views/play/events/_road.html.erb`, `app/views/organizers/_road_stat.html.erb`
- Modify: `app/views/shared/_event_ticket.html.erb` (inside `[data-ticket-date]`, after the date's span:
  `road_ticket_mark(event)`), `app/views/play/events/show.html.erb` (first in the side column:
  `render "play/events/road", event: event if road_card?(event)`), `app/views/organizers/show.html.erb` (first in
  `dl[data-organizer-stats]`: `render "organizers/road_stat", figures: @road_figures if @road_figures`),
  `app/controllers/organizers_controller.rb` (`@road_figures = Road::Board.organizer_figures(@organizer) if
  Features.on?(:road)`, nil when the organizer has no listed qualifier), `app/helpers/road_helper.rb`
  (`road_ticket_mark(event) -> String|nil`, `road_card?(event)`), `app/assets/tailwind/application.css` (`.rd-x-b`,
  `.rd-evcard`, `.rd-ostat` and the phone wrap of `.org-stats:has(.rd-ostat)` from the mock), locales
- Test: `test/controllers/road_marks_test.rb`, `test/system/road_marks_test.rb`

**Interfaces:**
- Consumes: `Event#road_listed?`, `RoadHelper#road_logo`, `#road_holders_line`.
- Produces: `span.rd-x.rd-x-b[data-road-mark]` (logo 32 px + `<b>×N</b>`), `section.rd-evcard[data-road-event]`,
  `div.rd-ostat[data-stat=euro]`; `Road::Board.organizer_figures(organizer) -> {tickets:, given:, to_give:}|nil`.

- [ ] **Step 1: Failing tests**: a listed qualifier's ticket on /events, /my-events and the landing has the mark; a
  non-qualifier, an excluded one and module off have none and their ticket markup equals today's (no extra
  element); the event page card before the end ("gives N tickets") and after ("Won by X", one chip per holder, "N
  still to give"); the organizer stat with given / to give, absent without qualifiers and with the module off.
  System: at 360 px the ticket's date text is not cut (`scrollWidth <= clientWidth` on the date's span) and the
  ticket's height equals a non-qualifier's; the organizer header has no sideways scroll at 390 and 360 px.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the two files plus `bin/rails test test/system/my_events_layout_test.rb test/system/event_page_boxes_test.rb test/controllers/organizers_controller_test.rb` → PASS.
- [ ] **Step 5: Commit**: "Road to Euro: the mark on tickets, event pages and organizer pages".

### Task 10: Whole-site check and pictures for the owner

**Files:**
- Modify: `CLAUDE.md` (one paragraph "Road to Euro" in the domain notes, after the Euro section)
- Test: everything

- [ ] **Step 1: Run** `bin/rails test` (2 workers) → 0 failures, 0 errors.
- [ ] **Step 2: Run** `PARALLEL_WORKERS=2 bin/rails test:system` → 0 failures, 0 errors (one run at a time, never
  two local runs together).
- [ ] **Step 3: Run** `bin/rubocop`, `bin/brakeman -q --no-pager`, `bundle exec herb analyze` on every changed view,
  `bin/rails "grindin:simulate[200]"` (the finish job changed) → clean.
- [ ] **Step 4: Pictures**: retake the owner's views (page computer and phone, dashboard cards, holders card,
  ticket mark, event card, organizer stat) with a local `zz_` screenshot test against the real code, compare with
  the approved mockups, fix any difference.
- [ ] **Step 5: Commit** `CLAUDE.md`; push the branch and open the PR only after the owner's OK (merge only with the
  five checks green).
