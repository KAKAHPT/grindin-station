# Circuit Final Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A circuit can end in a final tournament: the organizer sets the top X and the final, invites the seats from the circuit page, takes out who cannot go, and the final's winner is the circuit's champion.

**Architecture:** Three columns on `circuits`, a `circuit_final_removals` table and `event_invitations.declined_at`. `Circuits::FinalList` reads the seats from the ranked standings; three small services write (invite, take out, put back); everything sent is an ordinary `EventInvitation` of the final, so the event's Invitations tab, `Registrations::Enroll` and `InvitationsMailer.invited` are reused untouched.

**Tech Stack:** Rails 8.1, Postgres, Turbo, Tailwind 4, Herb, Minitest + Capybara headless Chrome.

**Spec:** `docs/superpowers/specs/2026-12-17-circuit-final-design.md` (read its "Calls made after the builder check").

## Global Constraints

- Nothing existing may change: a circuit with `ending == "standings"` renders and behaves exactly as before; an event that is no circuit's final cancels and invites exactly as before (except the new "I can't go" for any invited player of an invitation-only event).
- The final never adds circuit points and is never a circuit event of its own circuit.
- en/pt/es key for key (`test/i18n_parity_test.rb`); monochrome + gold #e9d58c; no emoji; TDD.
- Routes inside `constraints(Features.constraint(:circuits))`; organizer actions only on `Circuit.for_organizer(current_organizer)`.
- Phones at 390 and 360 px: nothing scrolls sideways, every button reachable.
- `final_spots` 1..512; `ending` in `Circuit::ENDINGS = %w[standings final]`.
- Every write audited (`AuditEvent::ACTIONS`): `circuit_final_set`, `circuit_final_invited`, `circuit_final_removed`, `circuit_final_put_back`, `invitation_declined`.
- Run tests one run at a time; before the push: rubocop, brakeman, herb, `bin/rails tailwindcss:build`.

## Review Focus

1. Two organizer clicks on Invite at once → each user invited once, one e-mail each (Task 3: concurrent-safe `create_or_find_by!`, test calls Invite twice → 0 new the second time).
2. A player in the top X with no account or a removed account → never invited, shown as `no_account` (Task 2 test).
3. A standings row changes after invites (a result corrected) → an invited player now below the seats still shows under "Also invited" (Task 2 test).
4. A seat whose player already registered in the final without an invitation (organizer added them) → state `registered`, never sent an invitation (Task 2 + 3 tests).
5. The final made a draft or canceled after linking → the card and public page show no Final line; Invite refused `final_not_open` (Task 3 + 5 tests).

---

### Task 1: Data, models, settings

**Files:**
- Create: `db/migrate/20261217100000_add_circuit_final.rb`, `app/models/circuit_final_removal.rb`
- Modify: `db/schema.rb` (by the migration only, never a dump of the dev DB: write the schema lines by hand to match), `app/models/circuit.rb`, `app/models/event.rb`, `app/models/event_invitation.rb`, `app/models/audit_event.rb`, `app/services/circuits/join.rb`, `app/controllers/organizer/circuits_controller.rb`, `app/views/organizer/circuits/_form.html.erb`, `config/locales/{en,pt,es}.yml`
- Test: `test/models/circuit_final_test.rb`, `test/controllers/organizer/circuit_final_settings_test.rb`

**Interfaces:**
- Produces: `Circuit::ENDINGS`; `Circuit#final?`; `Circuit#final_event` (belongs_to, class `Tournament`, optional); `Circuit#final_removals` (has_many `CircuitFinalRemoval`, `dependent: :delete_all`); `Circuit.final_choices(organizer, circuit) -> Relation<Tournament>`; `Event#final_circuit` (has_one Circuit by `final_event_id`, `dependent: :nullify`); `EventInvitation.standing` (scope, `declined_at: nil`), `EventInvitation#declined?`; `Event#invited?(user)` counts standing invitations only; `Event#declined_invitation?(user) -> Boolean`.

- [ ] **Step 1: Write the failing tests.** Model: `final` needs a final event and spots (errors on `final_event` / `final_spots`); spots 0 and 513 invalid, 1 and 512 valid; another organizer's tournament invalid; a League invalid (class); an event of this circuit invalid; a tournament that is another circuit's final invalid (`taken`); `standings` with nothing set valid and unchanged; `final_choices` leaves out canceled, this circuit's events and other circuits' finals, keeps this circuit's own final; `Event#invited?` false for a declined invitation; `Circuits::Join.call(final, circuit.id, by:)` returns `:refused` when the event is that circuit's final and `addable_events` leaves it out. Controller: PATCH update with `ending: "final", final_spots: 40, final_event_id:` saves, turns the tournament's `invitation_only` on, audits `circuit_final_set`; PATCH with `ending: "standings"` clears `final_event_id` and `final_spots` and leaves the old tournament's `invitation_only` as it was; edit page shows the section `[data-circuit-ending]`; a circuit saved without these fields (old form posts) keeps `standings`.
- [ ] **Step 2: Run them, see them fail** — `bin/rails test test/models/circuit_final_test.rb test/controllers/organizer/circuit_final_settings_test.rb` → errors (no columns).
- [ ] **Step 3: Migration** — `circuits.ending` string null false default "standings"; `circuits.final_event_id` uuid, FK events `on_delete: :nullify`, unique index; `circuits.final_spots` integer; `create_table :circuit_final_removals, id: :uuid` (circuit uuid FK cascade, player uuid FK cascade, removed_by_id uuid FK users nullify, timestamps, unique [circuit_id, player_id]); `event_invitations.declined_at` datetime. Run `bin/rails db:migrate` and `RAILS_ENV=test bin/rails db:migrate`; keep `db/schema.rb` limited to these additions (check `git diff db/schema.rb`).
- [ ] **Step 4: Models and Join** as in Interfaces. Validation messages via `errors.add(:final_event, :taken | :not_yours | :in_circuit)`, `errors.add(:final_spots, :inclusion)`; texts in `activerecord.errors.models.circuit.attributes.*` (en/pt/es). `Circuits::Join#call` returns `:refused` first when `@circuit&.final_event_id == @event.id`; `addable_events` adds `.where.not(id: final_event_id)` when set.
- [ ] **Step 5: Settings form and controller** — `circuit_params` adds `ending final_spots final_event_id`; on `standings` the controller sets both to nil before save; after a save where `final?` and `saved_change_to_final_event_id? || saved_change_to_ending?`, `final_event.update!(invitation_only: true)` unless already on, and `Audit.record("circuit_final_set", actor: current_user, subject: @circuit, final_event_id:, final_spots:)`. Form section `fieldset[data-circuit-ending]`: two radios (`organizer.circuits.ending.standings` / `.final`), then a box `[data-circuit-final-fields]` with `final_spots` (number 1..512) and `final_event_id` (select from `Circuit.final_choices`, "name · date"), help `organizer.circuits.ending.help` (says it turns Invitation only on, and a changed final keeps the invitations already sent). The box is hidden by CSS while standings is checked (`:has(input[value=standings]:checked)`), no JavaScript.
- [ ] **Step 6: Run the tests, see them pass**, plus `test/models/circuit_test.rb test/controllers/organizer/circuits_controller_test.rb test/services/circuits/*`.
- [ ] **Step 7: Commit** — "Circuit final: settings, the final tournament and its places".

### Task 2: The final list

**Files:**
- Create: `app/queries/circuits/final_list.rb`
- Test: `test/queries/circuits/final_list_test.rb`

**Interfaces:**
- Consumes: Task 1's models.
- Produces: `Circuits::FinalList.new(circuit)`; `Row = Data.define(:place, :standing, :player, :state)` with `state` in `%w[registered invited to_invite removed declined no_account]`; `#seats -> Array<Row>` (first `final_spots` rows not out); `#out -> Array<Row>` (out rows whose place is above the last seat's place); `#also_invited -> Array<Row>` (rows below the last seat holding a standing invitation, or registered); `#to_invite -> Array<Row>`; `#ready? -> Boolean`; `#events_left -> Integer`; `#room -> Integer or nil` (the final's `max_players` when below `final_spots`).

- [ ] **Step 1: Failing tests** — with 6 ranked standings and `final_spots: 3`: seats are places 1–3 `to_invite`; take out place 2 → seats 1, 3, 4 and out [2 removed]; place 3 declined → seats 1, 4, 5, out [2 removed, 3 declined]; a guest player at place 1 → `no_account`, never a seat; an anonymized user → `no_account`; a seat registered in the final (participant, not dropped) → `registered`; a standing invitation → `invited`; after the standings change so an invited player falls to place 6 → in `also_invited`; `ready?` false while one circuit event is not finished, true when all are (canceled ignored), false with no events or no final; `events_left` counts the unfinished ones; at most 4 queries for the list (`assert_queries_count` or Prosopite clean).
- [ ] **Step 2: Run, see them fail.**
- [ ] **Step 3: Implement** reading `circuit.standings.preload(player: :user)` once, the final's invitations (user_id → invitation), the final's participants `playing` (player_id set) and the removals (player_id set). Place = 1-based index in the ranked standings.
- [ ] **Step 4: Run, see them pass.**
- [ ] **Step 5: Commit** — "Circuit final: the list of seats from the standings".

### Task 3: Organizer actions and the Final section

**Files:**
- Create: `app/services/circuits/final/{invite,remove,put_back,refused}.rb`, `app/controllers/organizer/circuit_finals_controller.rb`, `app/views/organizer/circuits/_final.html.erb`
- Modify: `config/routes.rb`, `app/views/organizer/circuits/show.html.erb`, `app/assets/tailwind/application.css` (`.cf-*`), locales
- Test: `test/services/circuits/final_test.rb`, `test/controllers/organizer/circuit_finals_controller_test.rb`

**Interfaces:**
- Consumes: `Circuits::FinalList`.
- Produces: `Circuits::Final::Refused < StandardError` with `#reason` (`:no_final | :not_ready | :final_not_open | :registered`); `Circuits::Final::Invite.call(circuit, by:) -> Integer` (new invitations); `Circuits::Final::Remove.call(circuit, player, by:)`; `Circuits::Final::PutBack.call(circuit, player, by:)`. Routes (inside `resources :circuits`): `resource :final, only: [], controller: "circuit_finals" { post :invite; post :remove; delete :put_back }` → `invite_organizer_circuit_final_path(circuit)`, `remove_organizer_circuit_final_path(circuit, player_id:)`, `put_back_organizer_circuit_final_path(circuit, player_id:)`.

- [ ] **Step 1: Failing tests** — Invite: refused `no_final` / `not_ready` / `final_not_open` (final not `registration_open`); creates one invitation per `to_invite` seat with `invited_by`, enqueues `InvitationsMailer.invited` per new one, a second call returns 0 and sends nothing, audits `circuit_final_invited` with `count`. Remove: adds the removal, destroys the player's standing invitation, refused `registered`, audited; a second Remove is a no-op. PutBack: deletes the removal, audited. Controller: another organizer's circuit → 404/redirect like `show`; each action redirects to `organizer_circuit_path(circuit, anchor: "circuit-final")` with a notice (`organizer.circuits.final.invited`, count) or the refusal's alert (`organizer.circuits.final.refused.<reason>`); show page: `section#circuit-final[data-circuit-final-section]` and the nav link only when `final?`; seats `[data-final-seat]` with `data-state`; Invite button `[data-final-invite]` only when ready and `to_invite` any, label with N; provisional note `[data-final-provisional]` with events left while not ready; Take out `[data-final-remove]` not on registered seats; Put back `[data-final-put-back]` on removed rows; room warning `[data-final-room]`; a `standings` circuit's page has no Final section (no other change).
- [ ] **Step 2: Run, see them fail.**
- [ ] **Step 3: Implement.** Invite under `circuit.final_event.with_lock`: `EventInvitation.create_or_find_by!(event:, user:) { _1.invited_by = by }`, count only `previously_new_record?`, `deliver_later` after the transaction. The section as the page's other `co-sec` blocks: head (final's name linked to its organizer page, date, "Top X", champion once played — Task 5 fills the champion), then the rows (place, picture or initials, name, points, state word coloured: to invite grey, invited amber #fbbf24, registered green #6fd39a, out reasons red-ish #f87171 words), then out and also-invited groups. Phones (< 640 px): one column, the row's button under the name.
- [ ] **Step 4: Run, see them pass**, plus `test/controllers/organizer/circuits_controller_test.rb`.
- [ ] **Step 5: Commit** — "Circuit final: invite the top X, take out, put back, from the circuit page".

### Task 4: The player's "I can't go"

**Files:**
- Create: `app/services/invitations/decline.rb`
- Modify: `config/routes.rb` (`patch "decline_invitation"` in the tournaments' event_participants collection), `app/controllers/event_participants_controller.rb`, `app/views/play/events/_registration.html.erb`, `app/controllers/organizer/invitations_controller.rb` (invite again clears `declined_at`), `app/views/organizer/invitations/index.html.erb` (Declined word), `app/helpers/notifications_helper.rb` (group `ticket`, path), locales (`notifications.kinds.invitation_declined`, `flash.bell.invitation_declined`, `invitations.cant_go`, `invitations.declined`, `invitations.you_declined`)
- Test: `test/controllers/invitation_decline_test.rb`

**Interfaces:**
- Consumes: `EventInvitation.standing`, `Event#final_circuit`.
- Produces: `Invitations::Decline.call(invitation, by:)` (sets `declined_at`, audits `invitation_declined`, `Notify.organizers(event, kind: "invitation_declined", subject: invitation)`; no-op when already declined).

- [ ] **Step 1: Failing tests** — an invited, unregistered player sees `button[data-invitation-decline]` beside Register while `registration_open`, and alone while `registration_closed`; PATCH decline sets `declined_at`, bell notice, organizers notified (`invitation_declined`), the page then shows `[data-invitation-declined]` and no Register; Enroll refused for a declined player (`NotInvited`); a player with no invitation or already registered gets the alert `flash.alert.not_invited_now` and nothing changes; the organizer's Invite again clears `declined_at`; cancelling one's own registration before the swiss in a circuit's final declines the invitation and notifies; the same cancel in an invitation-only event that is no final leaves the invitation as it was; the notification text names the player and the event and opens `organizer_circuit_path(circuit, anchor: "circuit-final")` for a final, `organizer_tournament_invitations_path(event)` otherwise; `test/helpers/notifications_helper_test.rb` still passes (every kind has a group).
- [ ] **Step 2: Run, see them fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run, see them pass**, plus `test/controllers/event_participants_controller_test.rb test/controllers/organizer/invitations_controller_test.rb test/services/registrations/*`.
- [ ] **Step 5: Commit** — "Invitations: the player's I can't go; a final's seat passes on".

### Task 5: The champion on cards and pages

**Files:**
- Modify: `app/models/circuit.rb` (`#final_champion`), `app/queries/circuits/card_facts.rb`, `app/views/circuits/_card.html.erb`, `app/views/circuits/show.html.erb` (+ its controller if it needs the final preloaded), `app/views/organizer/circuits/_final.html.erb`, locales (`lists.circuits.card.final`, `lists.circuits.info.final_*`)
- Test: `test/queries/circuits/card_facts_test.rb`, `test/controllers/circuit_card_b_test.rb`, `test/controllers/circuit_final_public_test.rb`

**Interfaces:**
- Produces: `Circuit#final_champion -> EventParticipant or nil` (the finished final's `final_position == 1`); `CardFacts::Fact` gains `:final_event` and `:champion` (`NONE` both nil).

- [ ] **Step 1: Failing tests** — CardFacts: a final circuit whose final is finished → `champion` is the final's winner; not finished → `champion` nil, `final_event` the final; a draft or canceled final → `final_event` nil (only the events relation given counts); no extra query when no circuit has a final. Card: champion strip `[data-circuit-champion]` "Champion · name" when the final is played; while the circuit is over and the final is still to play, `[data-circuit-final]` "Final · town · day"; while running, Leader as today; a `standings` circuit renders exactly as before (existing `circuit_card_b_test` unchanged and passing). Public circuit page: `[data-circuit-final]` line with the final's link and "Top X", and the champion once played; none for a `standings` circuit.
- [ ] **Step 2: Run, see them fail.**
- [ ] **Step 3: Implement** (two queries more in CardFacts, only when some circuit is `final?`: the final events within the given events relation, the winners with `player: :user`).
- [ ] **Step 4: Run, see them pass.**
- [ ] **Step 5: Commit** — "Circuit final: the final's winner is the champion on the card and pages".

### Task 6: Look on computers and phones, docs, full run

**Files:**
- Create: `test/system/circuit_final_look_test.rb`
- Modify: `CLAUDE.md` (Circuit System: one bullet "Circuit final"), CSS fixes the test finds

- [ ] **Step 1: Failing system test** — the organizer page's Final section at 1280, 390 and 360 px: no horizontal scroll (`scrollWidth <= clientWidth`), every seat's name visible, buttons inside the screen; the circuit form's final fields show only with "A final event" checked; the event page's I can't go at 390 px beside/under Register without overflow.
- [ ] **Step 2: Run it** (`bin/rails test test/system/circuit_final_look_test.rb`), fix the CSS until green.
- [ ] **Step 3: Full checks** — `bin/rails test` (all green), the circuit, events, organizer-circuit and invitation browser tests, `bin/rubocop` on changed files, `bin/brakeman -q`, `bundle exec herb analyze app/views`, `bin/rails tailwindcss:build`.
- [ ] **Step 4: Commit** — "Circuit final: look on computers and phones, CLAUDE.md".
