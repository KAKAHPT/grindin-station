# Judge Center tools Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (native, chosen by the owner's "podes construir"). Steps use checkbox (`- [ ]`) syntax.

**Goal:** notes, deck checks, staff messages and the ⋯ seat menu in the Judge Center (tournaments and leagues).

**Architecture:** two insert-only tables (`judge_notes`, `deck_checks`) plus `event_messages.to_staff`; small
services that write, audit and refresh the Judge Center; modal pages (player sheet, table sheet, deck check) in the
existing `modal` frame, made permanent on Judge Center pages.

**Tech Stack:** Rails 8.1, Turbo frames/streams, Stimulus, Minitest + Capybara.

**Spec:** `docs/superpowers/specs/2026-12-12-judge-tools-design.md`

## Global Constraints

- en/pt/es key for key; no emoji, no `gray-`/`dark:`/purple in views; states as coloured words, never pills.
- Rubocop: double quotes, frozen string literal, line ≤ 120, AbcSize ≤ 17, block ≤ 25.
- CSS appended unlayered at the end of `app/assets/tailwind/application.css`.
- Roles: organizer and judge only (`allow_roles :organizer, :judge`); every id looked up inside the event.
- Body limits: note 1000, deck check text 1000, staff message `EventMessage::MAX_LENGTH` (300).

## Review Focus

1. Two judges writing at once: both rows saved, both Judge Centers refreshed, an open dialog survives the refresh.
2. A participant, pod or recipient id of another event: 404 / ignored, never saved.
3. Double click on Save: one row (submit buttons disabled while sending).
4. A player without a deck copy (link only, typed text, nothing) still gets a deck check.
5. Phones: the ⋯ menu is a bottom sheet, nothing scrolls sideways.

---

### Task 1: Tables and models
**Files:** migration `db/migrate/20261212120000_create_judge_tools.rb`; `app/models/judge_note.rb`,
`app/models/deck_check.rb`; `event.rb`, `event_participant.rb`, `event_message.rb`; `audit_event.rb` (3 actions);
tests `test/models/judge_note_test.rb`, `test/models/deck_check_test.rb`.
- `judge_notes`: event (fk cascade), user (fk nullify, null ok), event_participant (fk cascade, null ok), pod (fk
  nullify), `round_number`, `table_number`, `body` text ≤ 1000; index `[event_id, created_at]`, `event_participant_id`, `pod_id`.
- `deck_checks`: event, user, event_participant (not null), pod (nullify), `round_number`, `table_number`, `outcome`
  (`ok|problem`), `body` (required for problem, ≤ 1000), `started_at`; indexes as above.
- `event_messages.to_staff` boolean default false not null.
- Validations: participant or pod present (note), participant and pod belong to the note's event.
- [ ] failing model tests → migrate → models → green → commit.

### Task 2: Services
**Files:** `app/services/judge_notes/add.rb`, `app/services/deck_checks/record.rb`, `app/services/staff_messages/send.rb`; tests under `test/services/`.
- `JudgeNotes::Add.call(event:, author:, participant: nil, pod: nil, body:)` → note; fills round/table from the pod
  (participant's current seat in the desk round when no pod is given); audits; `LiveBroadcasts.refresh_judge_center`.
- `DeckChecks::Record.call(event:, judge:, participant:, pod:, outcome:, body:, started_at:)` → check; same.
- `StaffMessages::Send.call(event:, sender:, body:, to: nil)` → `Sent(message, recipients)`; recipients = owner +
  staff organizers/judges − sender, narrowed by `to` (user ids) inside that set; `Notification` kind `staff_message`.
- [ ] failing tests (incl. two notes at once, foreign ids, sender excluded) → services → green → commit.

### Task 3: Routes, controllers, views
**Files:** `config/routes.rb` (tournament + league blocks: `judge_sheets` show (participant), `table_sheets` show
(pod), `judge_notes` create, `deck_checks` new/create, `staff_messages` create); controllers under
`app/controllers/organizer/`; views `organizer/judge_sheets/show`, `organizer/table_sheets/show`,
`organizer/deck_checks/new`, `organizer/judge_calls/_table` (seat row + menus), `_center` (Latest notes, team
button, markers data), `organizer/event_messages/_composer` (local `staff:`); `InfractionsController#new` prefill
(`kind`, `category`, `description` from params, allowed values only); notifications group/text/path for
`staff_message`; privacy line; `content_for :permanent_modal` on both Judge Center pages; modal forms close the frame
on success (`modal-close#closeOnSuccess`). Tests: controller tests (roles, 404s, redirects), system tests (menu,
note marker + latest notes, deck check ok/problem → penalty form, staff message reaches the bell, phone sheet, a
refresh keeps an open dialog).
- [ ] failing tests → code → green → rubocop/brakeman/herb → commit.

### Task 4: Docs and full suite
- [ ] CLAUDE.md bullet; full unit + system suite green; PR.
