# Judge profile, phase 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Judges ask for a verified Judge badge, a site admin approves it, and an approved judge can show a judge view on their profile built from the judging Grindin already records; a judge can never play an event they judge.

**Architecture:** A `judge_requests` table copies the organizer waiting-list flow (`WaitlistSignup` + `/admin/organizers`); the approved state lives on `users.judge_*`; `event_staff.head_judge` marks one head judge per event without a new role; `infractions.given_by_user_id` records who gave each penalty from now on. The never-plays rule is two model validations plus a friendly guard in `Registrations::Enroll`. The judge view's numbers come from one query object, `Judges::Record`.

**Tech Stack:** Rails 8.1, Postgres (uuid keys), ERB, Stimulus, Tailwind v4 (unlayered rules at the end of `app/assets/tailwind/application.css`, then `bin/rails tailwindcss:build`), Minitest + Capybara.

**Spec:** `docs/superpowers/specs/2026-12-09-judge-profile-design.md` (owner approved 2026-12-09). Mockup: `public/zz-juiz-perfil.html` (never commit `public/zz-*`).

## Global Constraints

- Phase 1 only: no `events.accepting_judges`, no `judge_applications`, no Apply button (phase 2).
- No new permissions: a head judge can do exactly what a `judge` staff row can today; never touch `allow_roles`.
- Only site admins give or take the badge. `users.judge_*` columns are never in `AccountsController#account_params` except `judge_public` and `judge_available`.
- Judge view visible only when `Features.on?(:judges)` and `user.judge?` and `user.judge_public?` and `user.profile_visible_to?(viewer)`; the owner always sees their own. `users.show_results` does not affect it.
- Never-plays rule is NOT behind the `judges` switch; it runs on create (participant), and on create / role becoming `judge` / head judge mark set (staff row), never on every save.
- Judge figures count only events where the person has a `judge` staff row and the event started: tournaments `swiss single_elimination finished`, leagues `play finals closing closed finished`.
- Ruling time per call: `closed_at − acknowledged_at`, calls with `status: "closed"`, `acknowledged_by_user_id` = judge; leave out calls where that difference is under 1 second (closed straight from open); cap each at 3600 s.
- Penalty cards: warning `#e9d58c`, game loss `#f0a35e`, match loss `#e5735c` (two cards), disqualification `#d04a5a`; title line "N in all · last 12 months" (the 12-month part only when some counted penalty came from the audit).
- Figure band: Events, Head judge, Calls resolved, On rulings. No Players figure anywhere.
- Request text limits: experience 30–1000, credential ≤ 200, reference ≤ 200, languages ≤ 100, level ≤ 50, decline reason ≤ 300; a declined user may ask again 30 days after `declined_at`; one pending request per user.
- Every new locale key in `en`, `pt` and `es` (`test/i18n_parity_test.rb`); every new notification kind has a group in `NotificationsHelper::NOTIFICATION_GROUPS`; every new audit action in `AuditEvent::ACTIONS`.
- Command prefix: `export PATH=/opt/homebrew/bin:$PATH && eval "$(mise activate bash)" 2>/dev/null; export TMPDIR=/tmp/gsx LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8`.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Never commit `public/zz-*`, `zz-lixo-para-apagar.md`, a locally reordered `db/schema.rb` hunk unrelated to this work, or `test/system/zz_*`.

## Review Focus

1. A player who already dropped (or sits on the waiting list) is added as judge → refused; a dropped entry still counts as playing. (Task 2 test.)
2. A judge whose badge was revoked still has staff rows and old calls → the profile shows no badge and no switch, `?view=judge` falls back to the player view. (Task 8 test.)
3. An admin double-clicks Approve or approves an already decided request → second click refused with "not pending", no second notification. (Task 4 test.)
4. A judge with zero judged events turns the judge view on → the view renders with dashes, no division by zero, no empty penalty bars. (Task 7 and Task 8 tests.)
5. Head judge marked on a scorekeeper row, or a second head judge on the same event → refused / the first one cleared. (Task 6 test.)

---

### Task 1: Schema, `JudgeRequest`, user judge columns, `judges` module

**Files:**
- Create: `db/migrate/20261209120000_create_judge_profiles.rb`, `app/models/judge_request.rb`, `test/models/judge_request_test.rb`
- Modify: `app/models/user.rb`, `app/models/event_staff.rb` (association only), `app/models/infraction.rb` (association only), `app/models/features.rb`, `config/features.yml`, `config/locales/{en,pt,es}.yml` (`admin.modules.names.judges`, `admin.modules.descriptions.judges`), `test/models/features_test.rb` if it lists the names

**Interfaces:**
- Produces: `JudgeRequest` (`KINDS = %w[certified community]`, `PROGRAMMES = %w[judge_foundry ijp other]`, `WAIT = 30.days`, scopes `pending approved declined revoked`, `#pending?`, `belongs_to :user`, `belongs_to :decided_by, class_name: "User", optional: true`); `User#judge?` (`judge_since.present?`), `User#judge_requests`, `User#latest_judge_request`, `User#judge_request_allowed_at` (Time or nil = may ask now); `EventStaff#head_judge` boolean; `Infraction belongs_to :given_by, class_name: "User", foreign_key: :given_by_user_id, optional: true`; `Features.on?(:judges)`.

- [ ] **Step 1: Write the failing tests** in `test/models/judge_request_test.rb`:

```ruby
test "a certified request needs programme, level and credential" do
  request = JudgeRequest.new(user: users(:player_one), kind: "certified", experience: "x" * 30,
                             country: "PT", accepted_conduct: true)
  assert_not request.valid?
  assert request.errors.of_kind?(:programme, :inclusion)
  assert request.errors.of_kind?(:level, :blank)
  assert request.errors.of_kind?(:credential, :blank)
end

test "a community request needs a reference" do
  request = JudgeRequest.new(user: users(:player_one), kind: "community", experience: "x" * 30,
                             country: "PT", accepted_conduct: true)
  assert_not request.valid?
  assert request.errors.of_kind?(:reference, :blank)
end

test "experience 30 to 1000 characters and the conduct box are required" do
  request = JudgeRequest.new(user: users(:player_one), kind: "community", reference: "Ana, ana@x.pt",
                             experience: "short", country: "PT", accepted_conduct: false)
  assert_not request.valid?
  assert request.errors.of_kind?(:experience, :too_short)
  assert request.errors.of_kind?(:accepted_conduct, :accepted)
end

test "one pending request per user" do
  JudgeRequest.create!(valid_community(users(:player_one)))
  assert_not JudgeRequest.new(valid_community(users(:player_one))).valid?
end

test "a declined user may ask again 30 days later" do
  JudgeRequest.create!(valid_community(users(:player_one)).merge(declined_at: 2.days.ago))
  assert_in_delta 28.days.from_now, users(:player_one).judge_request_allowed_at, 5
  travel 29.days
  assert_nil users(:player_one).reload.judge_request_allowed_at
end
```

with a `valid_community(user)` helper returning `{ user:, kind: "community", reference: "Ana, ana@x.pt", experience: "x" * 40, country: "PT", languages: "Português", accepted_conduct: true }`. Also in `test/models/features_test.rb` (or a new line there): `assert_not Features.launch.fetch(:judges)`.

- [ ] **Step 2: Run them to see them fail**

Run: `bin/rails test test/models/judge_request_test.rb test/models/features_test.rb`
Expected: FAIL, `uninitialized constant JudgeRequest` / `key not found: :judges`.

- [ ] **Step 3: Write the migration `CreateJudgeProfiles`**

- `create_table :judge_requests, id: :uuid`: `user` (uuid ref, null false, fk), `kind` string null false, `programme`, `level`, `credential`, `experience` text null false, `reference`, `country` limit 2, `languages`, `accepted_conduct` boolean null false default false, `approved_at`, `declined_at`, `revoked_at` datetimes, `decided_by_id` uuid (fk users, `on_delete: :nullify`), `decline_reason` string, timestamps; unique index on `user_id` `where: "approved_at IS NULL AND declined_at IS NULL"` named `index_judge_requests_one_pending`.
- `add_column :users`: `judge_since` datetime, `judge_kind`, `judge_programme`, `judge_level` strings, `judge_country` string limit 2, `judge_languages` string, `judge_verified_at` datetime, `judge_public` boolean null false default false, `judge_available` boolean null false default true.
- `add_column :event_staff, :head_judge, :boolean, null: false, default: false`; unique index on `event_id` `where: "head_judge"` named `index_event_staff_one_head_judge`.
- `add_reference :infractions, :given_by_user, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }, index: true`.

`revoked_at` on the request is a ruling beyond the spec: the admin page needs to tell a revoked judge from an approved one.

- [ ] **Step 4: Implement `JudgeRequest`, the `User` methods and the module switch**

Validations: `kind` in `KINDS`; with `kind == "certified"`: `programme` in `PROGRAMMES`, `level` present ≤ 50, `credential` present ≤ 200; with `community`: `reference` present ≤ 200; `experience` length 30..1000; `country` `/\A[A-Z]{2}\z/` (normalise strip/upcase like `User`); `languages` ≤ 100; `accepted_conduct` acceptance; `decline_reason` ≤ 300; on create, no other pending request for the user (`errors.add(:base, :already_pending)`) and `user.judge_request_allowed_at.nil?` (`errors.add(:base, :wait)`). `revoked` scope = `revoked_at` set; `approved` = `approved_at` set and `revoked_at` nil. `User#judge_request_allowed_at`: the latest request's `declined_at + JudgeRequest::WAIT` when that is in the future, else nil. Add `judges` to `Features::NAMES`, to `config/features.yml` (`shared: false`, `test: true`, `staging: true`, comment "judge badge and judge view (2026-12-09)"), and the two module locale keys.

- [ ] **Step 5: Migrate and run the tests**

Run: `bin/rails db:migrate && bin/rails test test/models/judge_request_test.rb test/models/features_test.rb test/i18n_parity_test.rb`
Expected: PASS. Check `git diff db/schema.rb` holds only this migration's lines.

- [ ] **Step 6: Commit** `git add db/migrate/20261209120000_create_judge_profiles.rb db/schema.rb app/models config/features.yml config/locales test/models` → `git commit -m "Judges: requests table, user judge columns, head judge mark, judges module"`

---

### Task 2: A judge never plays the event they judge

**Files:**
- Create: `app/services/registrations/judge_of_event.rb`, `lib/tasks/judges.rake`, `test/models/judge_never_plays_test.rb`
- Modify: `app/models/event_participant.rb`, `app/models/event_staff.rb`, `app/services/registrations/enroll.rb`, `app/controllers/event_participants_controller.rb:12`, `app/controllers/league_registrations_controller.rb:16`, locales (`activerecord.errors.models.event_participant.attributes.base.judge_of_event`, `…event_staff.attributes.base.plays_in_event`, `flash.alert.judge_of_event`)

**Interfaces:**
- Consumes: `EventStaff#head_judge` (Task 1).
- Produces: `Registrations::JudgeOfEvent < StandardError`; `EventStaff.judges` scope (`where(role: "judge")`); rake `judges:overlaps`.

- [ ] **Step 1: Write the failing tests** (`TournamentBuilder` as in `test/models/event_staff_test.rb`; the judge is a user with a player):

```ruby
test "a judge of the event cannot be entered as a player" do
  EventStaff.create!(event: @tournament, user: @judge_user, role: "judge")
  entry = EventParticipant.new(event: @tournament, player: @judge_user.player, accepted_terms: true)
  assert_not entry.valid?
  assert entry.errors.of_kind?(:base, :judge_of_event)
end

test "a player of the event cannot be made judge, also dropped or on the waiting list" do
  [{}, { dropped: true }, { waitlisted: true, waitlist_position: 1 }].each do |state|
    entry = EventParticipant.create!({ event: @tournament, player: @judge_user.player, accepted_terms: true }.merge(state))
    staff = EventStaff.new(event: @tournament, user: @judge_user, role: "judge")
    assert_not staff.valid?, state.inspect
    assert staff.errors.of_kind?(:base, :plays_in_event)
    entry.delete
  end
end

test "a scorekeeper who plays is allowed; becoming judge later is refused" do
  EventParticipant.create!(event: @tournament, player: @judge_user.player, accepted_terms: true)
  staff = EventStaff.create!(event: @tournament, user: @judge_user, role: "scorekeeper")
  assert_not staff.update(role: "judge")
end

test "an old overlap does not block saving the entry later" do
  EventParticipant.create!(event: @tournament, player: @judge_user.player, accepted_terms: true)
  EventStaff.new(event: @tournament, user: @judge_user, role: "judge").save!(validate: false)
  entry = @tournament.event_participants.find_by(player: @judge_user.player)
  assert entry.update(dropped: true)
end

test "self-registration of a judge raises JudgeOfEvent" do
  EventStaff.create!(event: @tournament, user: @judge_user, role: "judge")
  assert_raises(Registrations::JudgeOfEvent) { Registrations::Enroll.call(event: @tournament, player: @judge_user.player) }
end
```

plus one controller test per path, asserting the flash: tournament self-registration (`flash.alert.judge_of_event`), league sign-up (same), organizer Add player by e-mail (response body includes the model message), staff tab add judge by e-mail for a tournament and a league (alert includes `plays_in_event` message).

- [ ] **Step 2: Run them to see them fail**

Run: `bin/rails test test/models/judge_never_plays_test.rb`
Expected: FAIL, entries and staff rows save; `uninitialized constant Registrations::JudgeOfEvent`.

- [ ] **Step 3: Implement**

- `EventParticipant`: `validate :not_judging_this_event, on: :create` — skips guests (no `player&.user_id`); `EventStaff.judges.exists?(event_id:, user_id: player.user_id)`.
- `EventStaff`: `validate :not_playing_this_event, if: :judge_check_needed?` where `judge_check_needed? = role == "judge" && (new_record? || will_save_change_to_role? || (will_save_change_to_head_judge? && head_judge))`; the check: `EventParticipant.joins(:player).exists?(event_id:, players: { user_id: })` (any state).
- `Registrations::Enroll.guard!`: `raise JudgeOfEvent if EventStaff.judges.exists?(event:, user_id: player.user_id)` after `AlreadyEnrolled`.
- Both registration controllers map `Registrations::JudgeOfEvent` to `flash.alert.judge_of_event` like `AlreadyEnrolled`.
- Copy: en "You are a judge of this event, so you cannot play in it." / staff "This person plays in this event, so they cannot judge it." (pt/es translated).
- `judges:overlaps`: prints `"<event name> (<event id>) · <user name> <e-mail>"` for every `judge` staff row whose user has a participant row in the same event, then `"N overlaps"`; deletes nothing.

- [ ] **Step 4: Run the tests**

Run: `bin/rails test test/models/judge_never_plays_test.rb test/models/event_staff_test.rb test/models/event_participant_test.rb test/controllers`
Expected: PASS.

- [ ] **Step 5: Commit** — "Judges: a judge never plays the event they judge (both directions, every path)"

---

### Task 3: Approve, decline, revoke (services, bell, e-mail, audit)

**Files:**
- Create: `app/services/judges/approve.rb`, `app/services/judges/decline.rb`, `app/services/judges/revoke.rb`, `app/mailers/judges_mailer.rb`, `app/views/judges_mailer/approved.{html,text}.erb`, `test/services/judges/decisions_test.rb`, `test/mailers/previews/judges_mailer_preview.rb`
- Modify: `app/models/audit_event.rb` (`judge_requested judge_approved judge_declined judge_revoked head_judge_marked`), `app/helpers/notifications_helper.rb` (group `"badge" => %w[judge_approved judge_declined judge_revoked judge_staff_revoked]`, icon path `"M14 4l6 6M10 8l6 6M12 6l-8 8 4 4 8-8M3 21h9"`; paths: the three `judge_approved/declined/revoked` → `account_path(locale:, anchor: "judge")`, `judge_staff_revoked` → the event's organizer page), `app/assets/tailwind/application.css` (`.notif-ic-badge`), locales (notification texts, mailer subject/body)

**Interfaces:**
- Consumes: `JudgeRequest`, `User` judge columns (Task 1).
- Produces: `Judges::Approve.call(request, by:) -> true | :not_pending`, `Judges::Decline.call(request, by:, reason:) -> true | :not_pending | :reason_needed`, `Judges::Revoke.call(request, by:) -> true | :not_approved`.

- [ ] **Step 1: Write the failing tests**

```ruby
test "approve copies the answers, notifies, mails and audits" do
  request = JudgeRequest.create!(certified(users(:player_one)))
  assert_emails(1) { perform_enqueued_jobs { assert Judges::Approve.call(request, by: users(:admin_user)) } }
  user = users(:player_one).reload
  assert user.judge?
  assert_equal %w[certified judge_foundry Level\ 2 PT], [user.judge_kind, user.judge_programme, user.judge_level, user.judge_country]
  assert_equal users(:admin_user), request.reload.decided_by
  assert Notification.exists?(user:, kind: "judge_approved")
  assert AuditEvent.exists?(action: "judge_approved", subject: request)
end

test "a decided request is not approved twice" do
  request = JudgeRequest.create!(certified(users(:player_one)))
  Judges::Approve.call(request, by: users(:admin_user))
  assert_equal :not_pending, Judges::Approve.call(request.reload, by: users(:admin_user))
  assert_equal 1, Notification.where(kind: "judge_approved").count
end

test "decline needs a reason; a judge's declined new request keeps the badge" do
  first = JudgeRequest.create!(certified(users(:player_one)))
  Judges::Approve.call(first, by: users(:admin_user))
  second = JudgeRequest.create!(certified(users(:player_one)).merge(level: "Level 3"))
  assert_equal :reason_needed, Judges::Decline.call(second, by: users(:admin_user), reason: " ")
  assert Judges::Decline.call(second, by: users(:admin_user), reason: "No proof of Level 3")
  assert users(:player_one).reload.judge?
  assert_equal "Level 2", users(:player_one).judge_level
end

test "revoke clears the badge, keeps staff rows and tells organizers of events not started" do
  request = JudgeRequest.create!(certified(users(:player_one)))
  Judges::Approve.call(request, by: users(:admin_user))
  EventStaff.create!(event: @open_tournament, user: users(:player_one), role: "judge")
  assert Judges::Revoke.call(request.reload, by: users(:admin_user))
  assert_not users(:player_one).reload.judge?
  assert_not users(:player_one).judge_public?
  assert EventStaff.exists?(event: @open_tournament, user: users(:player_one))
  assert Notification.exists?(user: @open_tournament.event_organizer.user, kind: "judge_staff_revoked")
  assert request.reload.revoked_at
end
```

- [ ] **Step 2: Run them to see them fail** — `bin/rails test test/services/judges/decisions_test.rb` → FAIL, `uninitialized constant Judges`.

- [ ] **Step 3: Implement the three services and the mailer**

Each runs in a transaction with `request.lock!` and returns the symbol before touching anything when the state is wrong. Approve: `judge_since ||= now`, `judge_verified_at = now`, kind/programme/level/country/languages copied (`judge_country` ← `country`, `judge_languages` ← `languages`), request `approved_at`, `decided_by`; then `Audit.record("judge_approved", actor: by, subject: request)`, `Notify.create_for([user.id], kind: "judge_approved", subject: request)`, `JudgesMailer.approved(user).deliver_later`. Decline: reason squished, 1..300; `declined_at`, `decline_reason`, `decided_by`; audit; notify `judge_declined`. Revoke: only on an approved, not revoked request; all `judge_*` columns back to nil / `judge_public: false`; `revoked_at`; audit; notify the user `judge_revoked`; notify the owners (`event.event_organizer.user_id`) of not-started events (Tournament `draft registration_open registration_closed`, League same) where the user has a `judge` staff row, kind `judge_staff_revoked`, subject the staff row. Notification texts name the event through `notification_words` (subject responds to `event` and `user`). Mailer copy follows `OrganizersMailer.approved`.

- [ ] **Step 4: Run** `bin/rails test test/services/judges test/helpers/notifications_helper_test.rb test/i18n_parity_test.rb` → PASS.

- [ ] **Step 5: Commit** — "Judges: approve, decline and revoke with bell, e-mail and audit"

---

### Task 4: `/admin/judges`

**Files:**
- Create: `app/controllers/admin/judges_controller.rb`, `app/views/admin/judges/index.html.erb`, `test/controllers/admin/judges_controller_test.rb`
- Modify: `config/routes.rb` (inside `namespace :admin`: `resources :judges, only: :index do patch :approve, :decline, :revoke, on: :member end`, not behind the `judges` constraint), `app/views/admin/_nav.html.erb` (tab `admin.nav.judges`, icon `gavel` if the sprite has one, else `shield-check`), locales `admin.judges.*`, `admin.nav.judges`

**Interfaces:**
- Consumes: Task 3 services.
- Produces: `admin_judges_path(filter:, q:)`, `approve_admin_judge_path(request)`, `decline_admin_judge_path(request, reason:)`, `revoke_admin_judge_path(request)`.

- [ ] **Step 1: Write the failing tests**: non-admin gets 404; admin sees a pending request's every answer and the person's count of events as `judge` staff; `filter=approved|declined|revoked` lists only those; `q` matches the user's name or e-mail; Approve twice → second redirect has `admin.judges.not_pending` alert; Decline without reason → alert `admin.judges.reason_needed` and the request stays pending; Revoke on an approved request → user no longer `judge?`.

- [ ] **Step 2: Run them to see them fail** — `bin/rails test test/controllers/admin/judges_controller_test.rb` → FAIL, no route.

- [ ] **Step 3: Implement** following `Admin::OrganizersController` (filters `pending approved declined revoked`, `search` over `users.name`/`users.email_address` via `joins(:user)`, 50 per page, `back_with`). Event counts in one query: `EventStaff.judges.where(user_id: ids).group(:user_id).count`. Rows use the admin table pattern (`admin_more` + `admin_detail_row` on phones), each with the answers, the profile link (`profile_path(user.handle)` when the handle exists), Approve, Decline (a small form with the reason field, `maxlength: 300`, required) and, on approved rows, Revoke with `turbo_confirm`.

- [ ] **Step 4: Run** the controller test plus `test/system/admin_look_test.rb` → PASS.

- [ ] **Step 5: Commit** — "Judges: admin page to approve, decline and revoke"

---

### Task 5: Account Judge card and the request form

**Files:**
- Create: `app/controllers/judge_requests_controller.rb`, `app/views/judge_requests/new.html.erb`, `app/views/accounts/_judge.html.erb`, `test/controllers/judge_requests_controller_test.rb`
- Modify: `config/routes.rb` (`resource :judge_request, only: %i[new create], path: "account/judge"` inside `constraints(Features.constraint(:judges))`), `app/views/accounts/show.html.erb` (render `accounts/judge` after the profile card when `Features.on?(:judges)`, `id="judge"`), `app/controllers/accounts_controller.rb:98` (add `:judge_public, :judge_available` to `account_params`), locales `judge_requests.*`, `accounts.show.judge.*`, `flash.bell.judge_requested`

**Interfaces:**
- Consumes: `JudgeRequest`, `User#judge_request_allowed_at`, `User#latest_judge_request` (Task 1).
- Produces: `new_judge_request_path`, `judge_request_path` (POST).

- [ ] **Step 1: Write the failing tests**: signed out → sign-in redirect; a valid community request → created, audited `judge_requested`, redirect to `account_path(anchor: "judge")` with `bell_notice`; a second while pending → refused with `activerecord…already_pending`; declined 2 days ago → the form page shows the date it opens again and POST is refused; the account page shows "Request sent on …" while pending, the reason and the wait after a decline, and the two switches plus "Certified judge · Judge Foundry Level 2" for a judge; PATCH `/account` with `user[judge_public]=1` turns it on and `user[judge_since]=…` is ignored; with `Features.switch!(:judges, false)` the card is absent and `/account/judge/new` is 404. Rate limit: 5 per 10 minutes per user (`rate_limit … by: -> { Current.user.id }`), as the organizer request.

- [ ] **Step 2: Run them to see them fail** — FAIL, no route.

- [ ] **Step 3: Implement** the controller (`new` builds `JudgeRequest.new(country: current_user.country)`; `create` with `params.expect(judge_request: %i[kind programme level credential experience reference country languages accepted_conduct])`, `user: current_user`; on error re-render `new` with 422). The form: a Certified · Community `seg` that shows or hides the certified fields (Stimulus not needed: two radio inputs and CSS `:has(input[value=certified]:checked)`), the country select via `country_options`, fields light on the account page's greys. The card's four states: not a judge (button "I'm a judge"), pending, declined (reason, and the button again after `judge_request_allowed_at`), judge (the two switches in the account form, programme and level, "Verified <date>", "Send a new request" when nothing is pending).

- [ ] **Step 4: Run** `bin/rails test test/controllers/judge_requests_controller_test.rb test/controllers/accounts_controller_test.rb test/integration/launch_phase_test.rb` → PASS.

- [ ] **Step 5: Commit** — "Judges: request form and Judge card on the account page"

---

### Task 6: Head judge mark in the Staff tabs, and who gave each penalty

**Files:**
- Modify: `app/models/event_staff.rb` (`#mark_head_judge!(on)`), `app/controllers/organizer/staff_controller.rb`, `app/controllers/organizer/leagues_controller.rb` (`head_judge_staff`), `config/routes.rb` (tournament `resources :staff` gets `patch :head_judge, on: :member`; league `patch "staff/:staff_id/head_judge", action: :head_judge_staff, as: :head_judge_staff`), `app/views/organizer/staff/index.html.erb` and the league staff tab partial, `app/controllers/organizer/infractions_controller.rb` (`@infraction.given_by = Current.user` in `create`), locales `organizer.staff.head_judge*`
- Test: `test/models/event_staff_test.rb`, `test/controllers/organizer/staff_head_judge_test.rb`, `test/controllers/organizer/infractions_given_by_test.rb`

**Interfaces:**
- Produces: `EventStaff#mark_head_judge!(on) -> true | false` (false with `errors` when the row is not `judge`); `Infraction#given_by`.

- [ ] **Step 1: Write the failing tests**: marking a judge row clears the mark on the event's other rows (one transaction); marking a scorekeeper row returns false with `errors.of_kind?(:head_judge, :judges_only)`; organizer PATCH toggles it and audits `head_judge_marked` (data `on: true/false`); a judge (not owner) gets the usual refusal (`require_owner` on tournaments, organizer role on leagues); the Staff list shows "Head judge" beside the row; an infraction created through `Organizer::InfractionsController#create` by a judge has `given_by` = that judge.

- [ ] **Step 2: Run them to see them fail** — FAIL.

- [ ] **Step 3: Implement**: `mark_head_judge!(on)`: when `on` and `role != "judge"` add the error and return false; otherwise `transaction { event.event_staff.where.not(id:).where(head_judge: true).update_all(head_judge: false) if on; update!(head_judge: on) }` (the never-plays check of Task 2 runs on `update!`). Button per judge row: "Make head judge" / "Head judge ✓ · Remove" (`button_to`, `button_classes(:secondary, size: :sm)`).

- [ ] **Step 4: Run** the three tests plus `test/controllers/organizer` → PASS.

- [ ] **Step 5: Commit** — "Judges: head judge mark on the staff row; infractions record who gave them"

---

### Task 7: `Judges::Record`, the numbers of the judge view

**Files:**
- Create: `app/queries/judges/record.rb`, `test/queries/judges/record_test.rb`

**Interfaces:**
- Consumes: `event_staff.head_judge`, `infractions.given_by_user_id` (Task 1).
- Produces: `Judges::Record.call(user, year: nil) -> Judges::Record::Result`, a `Data` with: `events` (Array of `Row = Data.define(:event, :head_judge, :players)`, newest first, filtered by `year` when given), `years` (Array of Integer, all judged years, newest first), `events_count`, `head_judge_count`, `calls_resolved`, `ruling_seconds`, `average_ruling_seconds` (nil with no calls), `longest_ruling_seconds` (nil with no calls), `extra_time_minutes`, `penalties` (Hash `"warning" "game_loss" "match_loss" "disqualification"` → Integer, all four keys always present), `penalties_total`, `penalties_from_audit` (Boolean), `results_corrected`, `rounds_closed`, `largest_event` (Integer or nil), `since` (Date or nil), `organizers_count`, `countries` (Hash ISO → events count), `plays` (Hash `Event#play` → count), `tournaments_count`, `leagues_count`, `months` (12 Hashes `{ month: Date, events: Integer, head_judge: Boolean }`, the 12 months up to the newest judged event). Totals ignore `year`.

- [ ] **Step 1: Write the failing tests** (build two started tournaments and one draft with `TournamentBuilder`; the judge has `judge` rows on all three, head judge on one):

```ruby
test "counts only started events where the person is judge" do
  record = Judges::Record.call(@judge)
  assert_equal 2, record.events_count
  assert_equal 1, record.head_judge_count
end

test "ruling time leaves out calls closed from open and caps a call at an hour" do
  call_for(@started, acknowledged_at: 10.minutes.ago, closed_at: 5.minutes.ago)      # 300 s
  call_for(@started, acknowledged_at: 3.hours.ago, closed_at: 1.minute.ago)          # capped 3600 s
  t = Time.current; call_for(@started, acknowledged_at: t, closed_at: t + 0.0005)     # left out
  call_for(@other_event_as_scorekeeper, acknowledged_at: 9.minutes.ago, closed_at: 1.minute.ago) # not a judged event
  record = Judges::Record.call(@judge)
  assert_equal 2, record.calls_resolved
  assert_equal 3900, record.ruling_seconds
  assert_equal 1950, record.average_ruling_seconds
  assert_equal 3600, record.longest_ruling_seconds
end

test "penalties: given_by first, older ones from the audit, removed ones not counted" do
  Infraction.create!(infraction_attrs(@started, penalty: "warning", given_by: @judge))
  old = Infraction.create!(infraction_attrs(@started, penalty: "game_loss"))
  Audit.record("infraction_added", actor: @judge, subject: old, event: @started, penalty: "game_loss")
  gone = Infraction.create!(infraction_attrs(@started, penalty: "match_loss", given_by: @judge))
  gone.destroy
  record = Judges::Record.call(@judge)
  assert_equal({ "warning" => 1, "game_loss" => 1, "match_loss" => 0, "disqualification" => 0 }, record.penalties)
  assert record.penalties_from_audit
end

test "a judge with no judged events gets zeros and nils" do
  record = Judges::Record.call(users(:player_two))
  assert_equal 0, record.events_count
  assert_nil record.average_ruling_seconds
  assert_nil record.largest_event
  assert_equal 0, record.penalties_total
end
```

- [ ] **Step 2: Run them to see them fail** — FAIL, `uninitialized constant Judges::Record`.

- [ ] **Step 3: Implement** in a handful of queries (Prosopite runs in tests): judged event ids from `EventStaff.judges.where(user:)` joined to events in the started states (Tournament `%i[swiss single_elimination finished]`, League `%i[play finals closing closed finished]`, use each class's enum so the integers cast); calls in SQL (`EXTRACT(EPOCH FROM closed_at - acknowledged_at)`, `>= 1`, `LEAST(…, 3600)`); penalties = `Infraction.where(given_by_user_id: user, event_id: ids).group(:penalty).count` + `Infraction.where(given_by_user_id: nil, event_id: ids, id: AuditEvent.where(action: "infraction_added", actor_user_id: user.id, subject_type: "Infraction").select(:subject_id)).group(:penalty).count`, `priority_skip` left out of the cards (ruling: the owner's four cards); `results_corrected` / `rounds_closed` = audit rows of those actions by the user on judged events; players per event = participants with `waitlisted: false` (dropped count, they played), one grouped count; `since` = earliest `start_time` date.

- [ ] **Step 4: Run** `bin/rails test test/queries/judges/record_test.rb` → PASS.

- [ ] **Step 5: Commit** — "Judges: the judge record (events, rulings, penalties, history)"

---

### Task 8: Badge, the Player | Judge switch and the judge view

**Files:**
- Create: `app/views/shared/_judge_badge.html.erb`, `app/views/profiles/_view_switch.html.erb`, `app/views/profiles/_judge.html.erb`, `app/helpers/judge_profile_helper.rb` (`ruling_time(seconds) -> String`: "9h 20m", "2m 37s", "24m", "–" for nil), `test/controllers/profile_judge_view_test.rb`, `test/system/profile_judge_view_test.rb`
- Modify: `app/controllers/profiles_controller.rb`, `app/views/profiles/show.html.erb` (badge after the name, switch in `.pf-banner` top-left or at the top of `.pf-head` without a banner, `render "profiles/judge"` instead of summary/toolbar/table when `@view == :judge`), `app/views/play/standings/_path.html.erb:20` (badge after the name when `user`), `app/assets/tailwind/application.css` (`.jv-*`, `.judge-badge`, `.jv-switch` at the end, then `bin/rails tailwindcss:build`), locales `profiles.judge.*`

**Interfaces:**
- Consumes: `Judges::Record` (Task 7), `User#judge?` (Task 1).
- Produces: `ProfilesController` sets `@judge_view_visible` (Boolean), `@view` (`:player | :judge`), `@record` (only for `:judge`).

- [ ] **Step 1: Write the failing tests**
  - Controller: a judge with `judge_public: false` → visitors get no `[data-judge-switch]` and `?view=judge` renders the player view; the judge themself sees the switch and a `[data-judge-hidden-note]`; `judge_public: true` → `?view=judge` shows `[data-judge-band]` with Events, Head judge, Calls resolved, On rulings, `[data-judge-type]` with "Certified judge · Judge Foundry Level 2", four `[data-penalty-card]`; `show_results: false` does not hide the judge view; a revoked judge (Review Focus 2) → no badge, no switch, `?view=judge` is the player view; `Features.switch!(:judges, false)` → no badge, no switch; zero judged events → the view renders with "–" (Review Focus 4); `?view=judge&year=2026` lists only 2026 rows; more than 6 rows show 6 and a "Show all N events" link (`all=1`).
  - Badge: `[data-judge-badge]` with the text "Judge" on `/p/:handle` and in the standings player path for a judge, never for others.
  - System: on a 390 px phone (`use_phone_viewport`) and a computer, the switch sits inside `.pf-banner` in its top-left quarter and clicking Judge shows `[data-judge-band]`; on the phone the penalty cards are two per row (`getBoundingClientRect` tops of cards 1 and 2 equal, card 3 lower).

- [ ] **Step 2: Run them to see them fail** — FAIL.

- [ ] **Step 3: Implement** following the mockup `public/zz-juiz-perfil.html` (the penalty block is the `.pa` option A there): band; type box (gold mark for certified, grey for community; country flag via `country_flag(user.judge_country)`, languages, "available for events" when `judge_available`, "Verified <date>"); Rulings tiles (average, longest, extra time given); Penalties given cards with the "N in all · last 12 months" line (Global Constraints); "Judging since <Month YYYY> · N organizers" with chips (plays, tournaments, leagues, countries with flags, largest event); events per month dots (gold = head judge month); then the events table (date, event with organizer, role; "Head judge" gold), year links from `@record.years`. The switch is two links (`?view=player` dropped to the bare path, `?view=judge`), `aria-current` on the active one. No cities (ruling: events have no city column, only a free `address`).

- [ ] **Step 4: Run** `bin/rails tailwindcss:build && bin/rails test test/controllers/profile_judge_view_test.rb test/system/profile_judge_view_test.rb test/controllers/profiles_controller_test.rb test/controllers/play/standings_player_test.rb` → PASS.

- [ ] **Step 5: Commit** — "Judges: Judge badge, Player | Judge switch and the judge view on the profile"

---

### Task 9: Privacy page, overlap check, docs

**Files:**
- Modify: privacy locale keys (`privacy.*`, a Judges line in en/pt/es: what a request stores, admins see it, what the judge view shows, off by default), `CLAUDE.md` (a "Judges (2026-12-09)" bullet under Authentication & Authorization or Tournament Day: tables, services, `/admin/judges`, `/account/judge`, never-plays rule, `judges:overlaps`, the module), `test/controllers/pages_controller_test.rb` (privacy page mentions judges)

- [ ] **Step 1: Write the failing test**: `get privacy_path` → body includes `I18n.t("privacy.judges_title")`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Add the privacy text and the CLAUDE.md bullet.**
- [ ] **Step 4: Full suite and checks**

Run: `bin/rails test && bin/rails test:system && bin/rubocop && bin/brakeman --no-pager && bin/rails judges:overlaps`
Expected: all green; `judges:overlaps` prints `0 overlaps` locally.

- [ ] **Step 5: Commit** — "Judges: privacy notice and docs"

After the branch is reviewed: one PR to `main` (staging), the owner tries it on staging with the module on there; production only on the owner's word, with `judges:overlaps` run on production before the module is switched on.
