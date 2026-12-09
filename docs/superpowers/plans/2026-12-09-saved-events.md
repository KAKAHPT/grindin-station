# Saved Events Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Players save events, see them in a Saved tab on /my-events, and get a bell notice when 5 or fewer places are left and when a TBA date is announced (the registration-open notice was dropped by the owner).

**Architecture:** A `saved_events` table (user, event, `notified` kinds). `SavedEvents::Notify` sends each kind once per save row to savers not registered in the event. The triggers live where the event changes: an `after_update_commit` on Event (state, `date_tba`), and an `after_commit` on EventParticipant that runs `SavedEvents::FewSeatsJob`. The save button posts to `SavedEventsController` and comes back as a Turbo Stream that redraws every button of that event.

**Tech Stack:** Rails 8.1, Minitest/Capybara, Turbo Streams (turbo-rails 2.0.23), Herb ERB, Tailwind v4 (unlayered rules at the end of `app/assets/tailwind/application.css`).

**Spec:** `docs/superpowers/specs/2026-12-09-saved-events-design.md`

## Global Constraints

- **Ruling (owner, during Task 1):** the `saved_registration_open` notice is dropped everywhere below. A published event can never move into registration_open (only drafts can, and drafts cannot be saved); the owner chose to drop the notice rather than allow reopening. Read every mention of it in this plan as removed.

- "Few places" = places left between 1 and 5, only when `maximum_participants.finite?`.
- One notice of each kind per save row (`saved_events.notified` holds the kinds sent).
- Notices go only to savers with no registration that is not dropped (`EventParticipant.playing`) in the event.
- Kinds: `saved_registration_open`, `saved_few_seats`, `saved_date_announced`; bell group `saved`; link to the event page.
- The date notice is tournaments only.
- Only visible events can be saved: `Tournament.visible` / `League.visible`, never `Event.visible` (the base class does not cast state names). Drafts and canceled events answer 404.
- en/pt/es key for key (`test/i18n_parity_test.rb`). Every new notification kind needs a group (`notifications_helper_test`).
- Herb: no `case/when` across tags; Rubocop Omakase (double quotes, `key: value`).
- Never commit `public/zz-*`, `test/system/zz_*`, `.playwright-cli/`, `zz-lixo-para-apagar.md`, a reordered `db/schema.rb` or the Advanced Swiss tables (add `db/schema.rb` hunks for `saved_events` only).

## Review Focus

1. A saver who is registered (or on the waiting list) gets no notice; one who dropped does. → Task 1 test "registered savers are skipped, dropped ones are not".
2. Places drop to ≤ 5 through an organizer adding a player or a waiting-list promotion, not only self-registration. → Task 1 test "a promotion from the waiting list can trigger the few places notice".
3. An event with no player limit never sends the few places notice. → Task 1 test "no limit, no few places notice".
4. A double tap on Save does not raise or create two rows. → Task 2 test "saving twice keeps one row".
5. A visitor or a draft/canceled event: no save, no error page. → Task 2 tests "a visitor is sent to sign in", "a draft cannot be saved".

---

### Task 1: SavedEvent, the notices and their triggers

**Files:**
- Create: `db/migrate/20261209200000_create_saved_events.rb`, `app/models/saved_event.rb`, `app/services/saved_events/notify.rb`, `app/jobs/saved_events/few_seats_job.rb`
- Modify: `app/models/event.rb` (has_many, callback), `app/models/event_participant.rb` (callback), `app/models/user.rb` (has_many), `app/helpers/notifications_helper.rb` (group `saved`, bookmark icon, kinds in `EVENT_PAGE_KINDS`), `app/assets/tailwind/application.css` (`.notif-ic-saved`), `config/locales/{en,pt,es}.yml` (`notifications.kinds.saved_*`)
- Test: `test/models/saved_event_test.rb`, `test/services/saved_events/notify_test.rb`

**Interfaces:**
- Produces: `SavedEvent` (`belongs_to :user`, `belongs_to :event`; unique `[user_id, event_id]`); `User#saved_events`; `Event#saved_events` (`dependent: :delete_all`); `SavedEvents::Notify.call(event, kind)` → Array of Notification; `SavedEvents::Notify::FEW_SEATS = 5`; `SavedEvents::FewSeatsJob.perform_later(event)`.

- [ ] **Step 1: Write the failing tests**

`notify_test.rb` (tournament fixture made visible, limit 8):
- "registration open notifies each saver once": state `registration_closed` → save by two users → `update!(state: "registration_open")` → 2 notifications of kind `saved_registration_open`, subject the event; close and reopen → still 2.
- "registered savers are skipped, dropped ones are not": saver A with a playing registration, saver B with a dropped one → only B notified.
- "date announced only when TBA is lifted": `date_tba: true` → save → `update!(date_tba: false)` → one `saved_date_announced`; an update of another field sends nothing.
- "few places when 5 or fewer are left": limit 8, 2 enrolled, save, enroll a third player (`perform_enqueued_jobs`) → one `saved_few_seats`; a fourth → still one.
- "a promotion from the waiting list can trigger the few places notice": waitlisted entry set `waitlisted: false` → notice sent.
- "no limit, no few places notice".
- "leagues get no date notice": a League with a saver and a date change → nothing.

`saved_event_test.rb`: unique per user and event; deleting the event or the user deletes the row.

- [ ] **Step 2: Run them, expect NameError / missing table**

Run: `bin/rails test test/models/saved_event_test.rb test/services/saved_events/notify_test.rb`

- [ ] **Step 3: Implement**

- Migration: uuid table, `user_id`/`event_id` uuid FKs, `notified` `string, array: true, default: [], null: false`, unique index.
- `SavedEvents::Notify.call(event, kind)`: rows of the event whose `notified` lacks `kind` and whose user has no `playing` registration (join through `players.user_id`); for each, `Notification.create!` and append the kind (`update_columns`). Returns the notifications.
- Event: `after_update_commit :notify_savers`: `saved_registration_open` when `saved_change_to_state?` and now `registration_open`; `saved_date_announced` when a Tournament's `saved_change_to_date_tba == [true, false]`.
- EventParticipant: `after_commit :check_few_seats, on: %i[create update]` → `SavedEvents::FewSeatsJob.perform_later(event)` when the row is playing and not waitlisted (on update only if `saved_change_to_waitlisted?`); skip when the event has no saves (`event.saved_events.exists?`).
- Job: `left = maximum_participants - playing_participants_count`; notify when `maximum_participants.finite?` and `left.between?(1, 5)`.
- Notification texts (en): "Registration is open for %{event}.", "Only a few places left in %{event}.", "%{event} has a date now."; pt/es equivalents. Group `"saved" => %w[saved_registration_open saved_few_seats saved_date_announced]`, bookmark icon path, kinds added to `EVENT_PAGE_KINDS`.

- [ ] **Step 4: Run Task 1 tests plus `test/helpers/notifications_helper_test.rb test/i18n_parity_test.rb`, expect PASS**

- [ ] **Step 5: Commit** (migration, schema hunk, model, service, job, callbacks, helper, CSS, locales, tests)

### Task 2: The save button

**Files:**
- Create: `app/controllers/saved_events_controller.rb`, `app/helpers/save_helper.rb`, `app/views/saved_events/update.turbo_stream.erb`
- Modify: `config/routes.rb` (`resource :save, only: %i[create destroy], controller: "saved_events"` under `resources :events, only: %i[index]` → `POST/DELETE /events/:event_id/save`), `app/views/shared/_event_ticket.html.erb` (cover bottom-right), `app/views/shared/_event_row.html.erb`, `app/views/shared/_event_header.html.erb` (left of share), `app/assets/tailwind/application.css` (`.save-btn`, `.save-btn-cov`, `[aria-pressed=true]` filled)
- Test: `test/controllers/saved_events_controller_test.rb`, `test/system/save_event_test.rb`

**Interfaces:**
- Consumes: `SavedEvent`.
- Produces: `SaveHelper#save_button(event, extra_class = nil, saved: nil)` → a `button_to` form (`data-save-event=<event.id>`, `aria-pressed`), or a link to `new_session_path` for visitors; `saved_event_ids` (memoised Set of the viewer's saved event ids, one query per request).

- [ ] **Step 1: Write the failing tests**

Controller: "saving and unsaving a visible event" (POST → 1 row, turbo stream replaces `[data-save-event='id']`; DELETE → 0); "saving twice keeps one row"; "a visitor is sent to sign in"; "a draft cannot be saved" (404); "a canceled event cannot be saved" (404); league too.
System: on /events grid, tap the save button on a ticket → `aria-pressed="true"` on it without leaving the page; the event page header shows it pressed.

- [ ] **Step 2: Run, expect routing errors**

- [ ] **Step 3: Implement** — `create` uses `find_or_create_by!` rescuing `RecordNotUnique`; event found with `Tournament.visible.or(...)`-free lookup: `Event.find(params[:event_id])` then 404 unless `event.class.visible.exists?(event.id)`. `respond_to` turbo_stream (`turbo_stream.replace_all "[data-save-event='#{id}']"` with the button) / html `redirect_back`. Label `saves.save` / `saves.saved` (en "Save" / "Saved"; pt "Guardar" / "Guardado"; es "Guardar" / "Guardado"). Bookmark SVG, 34 px round glass like `.share-btn`.

- [ ] **Step 4: Run, expect PASS; also `test/system/event_share_test.rb test/system/ticket_buttons_test.rb`**

- [ ] **Step 5: Commit**

### Task 3: The Saved tab on /my-events

**Files:**
- Modify: `app/controllers/my_events_controller.rb` (`?show=saved`, `@saved`), `app/views/my_events/_playing.html.erb` (third segment), `config/locales/*` (`my_events.tab_saved` with count, `my_events.none_saved`)
- Test: `test/controllers/my_events_controller_test.rb`

**Interfaces:**
- Consumes: `User#saved_events`.

- [ ] **Step 1: Write the failing tests** — "the Saved tab lists saved events not finished and not registered, soonest first" (three saves: one upcoming, one finished, one the viewer is registered in → only the first, count 1 in the tab); "an empty Saved tab says how to save"; rows and grid views both render.

- [ ] **Step 2: Run, expect failure**

- [ ] **Step 3: Implement** — saved visible events (`Tournament.visible` + `League.visible` ids), not finished, end_time not past, minus `@participants` keys (registrations not dropped), ordered by `start_time`; rows through `_upcoming_rows` (no "where you stand" for unregistered: show the players count and View event / Register), grid through `shared/ticket_grid`; search `?q=` applies.

- [ ] **Step 4: Run, expect PASS; also `test/system/my_events_layout_test.rb`**

- [ ] **Step 5: Commit**

### Task 4: Privacy page and CLAUDE.md

- [ ] Privacy: `privacy.*` events line mentions saved events (en/pt/es). CLAUDE.md: one bullet "Saved events (2026-12-09)". Run `test/i18n_parity_test.rb`, rubocop, brakeman, the full suite. Commit, push, open the PR.
