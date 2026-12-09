# Moxfield decks Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Players keep Moxfield decks in My decks, register with a frozen copy, staff read that copy during the
event, and the copy is public in the final standings' Player path when the player allows it.

**Architecture:** One HTTP client (`Moxfield::Client`) turns a deck into a plain snapshot hash. One job
(`Moxfield::ImportJob`), limited to one run at a time site-wide and sleeping the interval after each call, writes the
snapshot onto a `Deck` (My decks) or straight onto an `EventParticipant` (staff entries). Registration freezes a
ready deck's snapshot onto the participant; views read only stored snapshots, never Moxfield.

**Tech Stack:** Rails 8.1, Solid Queue (`limits_concurrency`), Turbo Streams, Stimulus, Tailwind v4 (unlayered CSS
at the end of `app/assets/tailwind/application.css`), Minitest + WebMock + Capybara.

**Spec:** `docs/superpowers/specs/2026-12-09-moxfield-decks-design.md`

## Global Constraints

- User agent: `ENV["MOXFIELD_USER_AGENT"]` (form `MoxKey; <key>`). Never logged, never in an exception message,
  audit row, view or test output. Unset or blank = `Moxfield.enabled?` false = import off, the old link field and
  commander picker stay.
- Endpoint `https://api2.moxfield.com/v3/decks/all/{publicId}`, header `User-Agent`. 200 = deck; 404 (private or
  missing, same JSON problem body) = `unreadable`; anything else (HTML 403, 429, 5xx, timeout) = `unavailable`.
- One Moxfield request at a time for the whole site; after each, wait `Moxfield.interval`: 2 s production, 4 s when
  `Staging.on?`, 0 in test (owner, 2026-12-09: "special attention" to the one-per-second rule; many players updating
  at once must wait in a queue, spaced by more than one second). Two locks, so one failing never breaks the rule:
  the job's Solid Queue concurrency limit (one run at a time) and `Moxfield::Throttle` (a Postgres advisory lock plus
  the time of the last call, which every call waits on before it goes out). Staging and production share the IP:
  2 s + 4 s keeps the two together under one call per second.
- Per player: at most 10 imports (adds + refreshes) a minute (`rate_limit` on `decks#create`/`#refresh`), and each
  deck's Refresh once a minute.
- No page calls Moxfield while rendering. Free for every signed-in player (no organizer tier, no feature switch).
- A registered list is seen only by the event's staff until the event is `finished`; then in the Player path only
  if `EventParticipant#decklist_public?`. Guests and removed accounts: never public.
- Copy (en/pt/es, keys under `decks.*` unless said): "Your decklist will be seen only by the judge team during the
  event." / "At the end of the event, your decklist will be made public." / "Your decklist stays private after the
  event (change this in your account)." / "Confirm that this is the deck you want to play. After submitting you will
  have to re-import the deck in order to make changes." / "We could not read this deck. Check that it is Public or
  Unlisted on Moxfield and that the link is right, then try again." / "Moxfield is not answering right now. Try again
  in a few minutes." / "When this event ends, your decklist will be public. You can turn this off in your account." /
  "Confirm your deck on the event page to freeze the list the judges see." / "Share my decklists when an event ends"
  / "As registered on %{date}" / "Current version on Moxfield".
- Update date: green `#86e8a8` when `imported_at` is within 7 days, orange `#ffbd7a` otherwise; plain letters,
  weight 500, no box, no dot.
- Mana symbols from `app/assets/images/mana/{W,U,B,R,G,C}.svg` (copies of `https://svgs.scryfall.io/card-symbols/X.svg`),
  never hotlinked. Commander art from `https://cards.scryfall.io/art_crop/front/a/b/<scryfall_id>.jpg`.
- Repo rules: `# frozen_string_literal: true`, double quotes, `params.expect`, `bin/rubocop` clean, i18n parity test,
  `bell_notice:` for player confirmations, never commit `public/zz-*`, `db/schema.rb` only with this plan's tables
  (the local DB has Advanced Swiss tables: never add `last_round_skip_offers` or `rounds.pairing_variant`).

## Review Focus

1. Many players registering or refreshing at once (a registration day): never two Moxfield calls at once nor faster
   than the interval, even if the job limit fails → Task 2 tests `import job is limited to one at a time and waits the
   interval`, `throttle spaces two calls by the interval`; Task 3 test `an eleventh import in a minute is refused`.
2. The user agent leaking through an error (Moxfield down, timeout) → Task 1 test `failures never carry the user agent`.
3. A player removes a deck from My decks, or refreshes it, after registering → the registration's copy must not
   change → Task 4 tests `removing a deck keeps the registration copy`, `refreshing a deck keeps the registration copy`.
4. A tampered form sends another user's `deck_id`, or a deck still importing → refused → Task 5 test
   `registering with someone else's deck is refused`.
5. Sharing on but the event not finished, or a guest entry → nothing public → Task 7 tests
   `deck tab hidden before the event finishes`, `guest decklist never public`.

---

### Task 1: Moxfield client and snapshot

**Files:**
- Create: `app/services/moxfield.rb`, `app/services/moxfield/client.rb`
- Create: `test/fixtures/files/moxfield/deck.json` (trimmed copy of `~/Desktop/moxfield-jrEYWVwmNkmcu1ykoAIHBg.json`:
  keep `name format visibility publicId publicUrl lastUpdatedAtUtc colorIdentity` and `boards.{commanders,mainboard,
  sideboard}.cards.*.{quantity,card.{name,type_line,scryfall_id}}`, drop everything else incl. `createdByUser`/`authors`)
- Test: `test/services/moxfield/client_test.rb`, `test/services/moxfield_test.rb`

**Interfaces:**
- Produces: `Moxfield.enabled? -> Boolean`, `Moxfield.user_agent -> String | nil`, `Moxfield.interval -> Numeric`,
  `Moxfield.public_id(link) -> String | nil` (from `EventParticipant::MOXFIELD_DECK`), `Moxfield.deck_url(public_id)`.
- Produces: `Moxfield::Client.fetch(public_id) -> Hash` (string keys): `"moxfield_id"`, `"name"`, `"url"`,
  `"commanders"` (Array<String>), `"commander_scryfall_ids"` (Array<String>), `"color_identity"` (String in WUBRG
  order, `"C"` when empty), `"card_count"` (Integer, mainboard + commanders), `"cards"` and `"sideboard"`
  (Array of `{"name","quantity","group"}`, sorted by name), `"moxfield_updated_at"` (ISO 8601 String).
  Groups: `Moxfield::GROUPS = %w[Creature Planeswalker Battle Instant Sorcery Artifact Enchantment Land Other]`,
  first match in that order on the front face (`type_line.split("//").first`).
- Produces: `Moxfield::Unreadable` and `Moxfield::Unavailable` (both `< Moxfield::Error < StandardError`).

- [ ] **Step 1: Write the failing tests**

```ruby
test "fetch turns a deck into a snapshot" do
  stub_request(:get, "https://api2.moxfield.com/v3/decks/all/jrEYWVwmNkmcu1ykoAIHBg")
    .with(headers: { "User-Agent" => "MoxKey; test" })
    .to_return(status: 200, body: file_fixture("moxfield/deck.json").read, headers: { "Content-Type" => "application/json" })
  deck = with_env("MOXFIELD_USER_AGENT" => "MoxKey; test") { Moxfield::Client.fetch("jrEYWVwmNkmcu1ykoAIHBg") }
  assert_equal "4CP", deck["name"]
  assert_equal ["Kraum, Ludevic's Opus", "Tymna the Weaver"], deck["commanders"]
  assert_equal "WUBR", deck["color_identity"]
  assert_equal 100, deck["card_count"]
  assert_equal 15, deck["cards"].select { |c| c["group"] == "Creature" }.sum { |c| c["quantity"] }
  assert_equal 25, deck["cards"].select { |c| c["group"] == "Land" }.sum { |c| c["quantity"] }
  assert_equal "2026-08-14T16:00:40.227Z", deck["moxfield_updated_at"]
end
test "a 404 is unreadable" # stub 404 JSON problem body → assert_raises(Moxfield::Unreadable)
test "an HTML 403, a 429, a 500 and a timeout are unavailable" # each → assert_raises(Moxfield::Unavailable)
test "failures never carry the user agent" # every raised error: refute_includes error.message, "MoxKey"
test "public_id reads a Moxfield link" # "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg" → id; "https://x.com/decks/a" → nil
test "enabled only with a user agent" # unset/blank → false
test "interval is 4 s on staging, 2 s in production, 0 in test"
```

- [ ] **Step 2: Run** `bin/rails test test/services/moxfield_test.rb test/services/moxfield/client_test.rb` — Expected: FAIL (uninitialized constant Moxfield).
- [ ] **Step 3: Implement** with `Net::HTTP` (open/read timeouts 10 s), `JSON.parse`; rescue `Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, JSON::ParserError` into `Unavailable` with a fixed message (`"Moxfield is unavailable (status N)"`). `interval`: `Rails.env.test? ? 0 : (Staging.on? ? 4 : 2)` (`Staging` from `lib/staging.rb`, guard with `defined?(Staging)`).
- [ ] **Step 4: Run** the same tests — Expected: PASS.
- [ ] **Step 5: Commit** `Moxfield client: one deck to a snapshot, typed failures`.

### Task 2: Decks table, Deck model and the import job

**Files:**
- Create: migration `create_decks`: `user_id` uuid FK (cascade), `moxfield_id` string null false, `name` string,
  `state` string default `"importing"` null false, `failure` string, `data` jsonb default `{}` null false,
  `imported_at`, `refreshed_at` datetimes; unique index `[user_id, moxfield_id]`.
- Create: `app/models/deck.rb`, `app/jobs/moxfield/import_job.rb`
- Modify: `app/models/user.rb` (`has_many :decks, dependent: :destroy`)
- Test: `test/models/deck_test.rb`, `test/jobs/moxfield/import_job_test.rb`, `test/fixtures/decks.yml` (one ready deck
  for `users(:one)` with the Task 1 snapshot in `data`)

**Interfaces:**
- Consumes: `Moxfield::Client.fetch`, `Moxfield.public_id`, `Moxfield.interval`.
- Produces (both `Deck` and, in Task 4, `EventParticipant` implement the import target interface):
  `#moxfield_id -> String`, `#apply_import(snapshot Hash) -> void`, `#import_failed(kind Symbol) -> void`
  (`:unreadable | :unavailable`).
- Produces: `Deck::STATES = %w[importing ready failed]`, `Deck#ready?`, `Deck#fresh?` (`imported_at >= 7.days.ago`),
  `Deck#refreshable?` (`refreshed_at.nil? || refreshed_at < 1.minute.ago`), `Deck#refresh! -> Boolean` (false when
  not refreshable; else state importing, `refreshed_at = now`, enqueue), `Deck.add(user, link) -> Deck`
  (find or create by `Moxfield.public_id(link)`, state importing, enqueue; nil when the link is not Moxfield's).
- Produces: `Moxfield::Throttle.call { block }` in `app/services/moxfield/throttle.rb`: inside a transaction takes
  `pg_advisory_xact_lock(<fixed bigint for "moxfield">)`, reads `site_settings` key `moxfield.last_call_at`, sleeps
  until `last + Moxfield.interval`, yields (the HTTP call), writes the new time; `Moxfield::Client.fetch` calls the
  network only inside it.
- Produces: `Moxfield::ImportJob.perform_later(target)`; queue `:moxfield`;
  `limits_concurrency to: 1, key: ->(*) { "moxfield" }, duration: 5.minutes`; `retry_on Moxfield::Unavailable,
  attempts: 4, wait: :polynomially_longer` then `target.import_failed(:unavailable)`; `Moxfield::Unreadable` →
  `target.import_failed(:unreadable)` at once. After every call (success or failure) `sleep(Moxfield.interval)`.
  Broadcast: `Deck#apply_import`/`#import_failed` call `broadcast_replace_later_to [user, :decks]` with
  `decks/_deck` (Task 3 adds the partial; until then guard with `respond_to?` is not allowed — add the partial stub
  in this task: a `<div id=dom_id(deck)>` with the name).

- [ ] **Step 1: Failing tests:** `add creates an importing deck and enqueues the job`; `add returns the same deck for the
  same link`; `apply_import stores the snapshot, name and imported_at and marks ready`; `import_failed marks failed with
  the kind`; `refresh is refused within a minute`; `import job is limited to one at a time and waits the interval`
  (assert `Moxfield::ImportJob.concurrency_limit == 1`, `concurrency_key` constant, and a stubbed `sleep` receives
  `Moxfield.interval` once per perform); `throttle spaces two calls by the interval` (interval stubbed to 0.2 s, two
  threads call `Throttle.call`, the recorded start times differ by ≥ 0.2 s); `import job marks unreadable decks failed
  without retrying`.
- [ ] **Step 2: Run** `bin/rails test test/models/deck_test.rb test/jobs/moxfield` — Expected: FAIL.
- [ ] **Step 3: Implement** the migration (`bin/rails db:migrate`, then keep only this table's lines in `db/schema.rb`),
  model and job. Add `moxfield` to the worker queues in `config/queue.yml` only if `"*"` does not already take it (it does: no change).
- [ ] **Step 4: Run** the tests — Expected: PASS.
- [ ] **Step 5: Commit** `Decks: My decks rows and the one-at-a-time Moxfield import job`.

### Task 3: My decks page

**Files:**
- Create: `app/controllers/decks_controller.rb` (`index`, `create`, `refresh` (PATCH member), `destroy`), routes
  `resources :decks, only: %i[index create destroy] do patch :refresh, on: :member; get :preview, on: :member end`
- Create: `app/views/decks/index.html.erb`, `_deck.html.erb` (card), `_list.html.erb` (grouped list, locals
  `snapshot:`, `limit: nil`), `_preview.html.erb` (Task 5 uses it), `app/helpers/decks_helper.rb`
- Create: `app/assets/images/mana/{W,U,B,R,G,C}.svg`
- Modify: `app/views/shared/_topbar.html.erb` (both menus: "My decks" after My events, icon `layers` if in the
  sprite, else `calendar-check`'s neighbour the owner sees in the mockup), `config/locales/{en,pt,es}.yml`,
  `app/assets/tailwind/application.css` (`.deck-*` rules at the end)
- Test: `test/controllers/decks_controller_test.rb`, `test/helpers/decks_helper_test.rb`, `test/system/my_decks_test.rb`

**Interfaces:**
- Consumes: `Deck.add`, `Deck#refresh!`, `Deck#fresh?`.
- Produces: `DecksHelper#mana_symbols(color_identity) -> SafeBuffer` (one `<img>` per letter, alt = letter),
  `DecksHelper#deck_updated(deck_or_time) -> SafeBuffer` (`<span class="deck-fresh|deck-stale" data-deck-updated>`),
  `DecksHelper#commander_art_urls(snapshot) -> Array<String>`, partials `decks/_list` and `decks/_preview` (locals
  `deck:`).

- [ ] **Step 1: Failing tests:** controller — signed-out redirects to sign-in; index lists only the viewer's decks;
  create with a Moxfield link adds an importing deck and enqueues; create with another site's link shows the
  "only Moxfield" error; `an eleventh import in a minute is refused`; refresh within a minute is refused with the time left; destroy removes only the viewer's deck
  (another user's id → 404). Helper — `deck_updated` green within 7 days, orange after; `mana_symbols("WUBR")` has 4 images.
  System — the page shows the card with commanders, four mana images, the green date and the three buttons; a failed
  `unreadable` deck shows the unreadable sentence and Try again; the picture menu has My decks.
- [ ] **Step 2: Run** them — Expected: FAIL.
- [ ] **Step 3: Implement.** Page layout as the mockup (`public/zz-mydecks.html` section 2), in the site's cards:
  add box (light field `#eef0f2`, white Add deck), grid of cards (`grid-cols-1 sm:grid-cols-2 lg:grid-cols-3`),
  art halves for two commanders. `turbo_stream_from current_user, :decks` on the page. Create/refresh/destroy answer
  `bell_notice:` redirects (and a turbo stream when requested).
- [ ] **Step 4: Run** them — Expected: PASS.
- [ ] **Step 5: Commit** `My decks: page, menu entry, mana symbols`.

### Task 4: Registration copy, player setting, event rule

**Files:**
- Create: migration `add_deck_copy_and_decklist_rule`: `event_participants.deck_snapshot` jsonb, `deck_snapshot_at`
  datetime, `deck_id` uuid FK `on_delete: :nullify`; `users.share_decklists` boolean default true null false;
  `events.decklist_rule` string default `"player"` null false; data: `UPDATE events SET decklist_rule = 'organizer'
  WHERE state = 'finished'`.
- Modify: `app/models/event_participant.rb`, `app/models/event.rb`, `app/models/deck.rb` (`has_many :event_participants, dependent: :nullify`)
- Test: `test/models/event_participant_deck_test.rb`

**Interfaces:**
- Produces: `EventParticipant#freeze_deck(deck) -> void` (requires `deck.ready?`; sets `deck`, `deck_snapshot =
  deck.data`, `deck_snapshot_at = Time.current`, `decklist = deck.data["url"]`, `commander` via `write_attribute`
  with `commanders.join(" / ")`); import-target interface (`moxfield_id` from `decklist`, `apply_import` sets
  `deck_snapshot`/`deck_snapshot_at` and commander when blank, `import_failed` does nothing);
  `EventParticipant#decklist_public? -> Boolean`: `event.finished?` and `decklist.present?` and
  (`event.decklist_rule == "organizer"` ? `event.show_decklists` : `player.user&.share_decklists` == true and the
  user is not anonymised); `Event::DECKLIST_RULES = %w[player organizer]`.

- [ ] **Step 1: Failing tests:** `freeze_deck copies the snapshot, link and commanders`; `removing a deck keeps the
  registration copy`; `refreshing a deck keeps the registration copy`; `decklist_public? needs a finished event`;
  `player rule follows the player's setting, read live`; `organizer rule follows show_decklists`;
  `guest decklist never public`; `removed account decklist never public`.
- [ ] **Step 2–4:** run (FAIL), implement, run (PASS).
- [ ] **Step 5: Commit** `Registration deck copy, share_decklists, events.decklist_rule`.

### Task 5: Deck box at registration (tournaments, leagues, My events ticket)

**Files:**
- Create: `app/views/decks/_picker.html.erb` (locals `form:`, `participant:`, `event:`), Stimulus
  `app/javascript/controllers/deck_picker_controller.js` (loads `GET /decks/:id/preview` into a turbo frame on change;
  the Import button posts the pasted link to `decks#create` as a turbo stream that adds the importing option and
  card; Confirm stays disabled until the picked deck is ready)
- Modify: `app/views/play/events/_registration.html.erb`, `app/views/play/events/_you.html.erb`,
  `app/views/leagues/_deck_fields.html.erb`, `app/views/shared/_event_ticket_panel.html.erb` (render the picker when
  `Moxfield.enabled?`, else the current fields unchanged); `app/controllers/event_participants_controller.rb`,
  `app/controllers/league_registrations_controller.rb` (shared concern `DeckChoice`, `app/controllers/concerns/deck_choice.rb`)
- Test: `test/controllers/deck_choice_registration_test.rb`, `test/system/register_with_deck_test.rb`

**Interfaces:**
- Consumes: `Deck`, `EventParticipant#freeze_deck`, `decks/_preview`, `decks#preview`.
- Produces: params `event_participant[deck_id]`; `DeckChoice#apply_deck_choice(participant) -> true | String`
  (error message): `deck_id` → `current_user.decks.find_by(id:)`, must be `ready?`, then `freeze_deck`; no `deck_id`
  but a `decklist` link → allowed (link only, today's path) when `!Moxfield.enabled?` or the user's deck for that link
  failed `unavailable`; refused with the unreadable sentence when that deck failed `unreadable`; with import on and no
  such deck yet → `Deck.add` and refuse with "Importing… confirm when it is ready".

- [ ] **Step 1: Failing tests:** `registering with a ready deck freezes its copy`; `registering with someone else's deck
  is refused`; `registering with a deck still importing is refused`; `an unreadable deck is refused with the message`;
  `with import off the link field works as before` (existing tests keep passing); league sign-up and update use the
  same choice; the ticket's PATCH uses it; system: pick a deck, see the preview with mana symbols, the green date, the
  two note lines (sharing off → the private line with the account link), the confirm sentence, register.
- [ ] **Step 2–4:** run (FAIL), implement, run (PASS) plus `bin/rails test test/controllers/event_participants_controller_test.rb test/controllers/league_registrations_controller_test.rb`.
- [ ] **Step 5: Commit** `Registration: pick a My decks deck, preview, confirm and freeze`.

### Task 6: Staff read the copy; staff entries import onto the registration

**Files:**
- Create: `app/controllers/organizer/decklists_controller.rb` (`show`, `staffed_event`, participant of that event),
  routes under both `organizer/tournaments/:tournament_id` and `organizer/leagues/:league_id`:
  `resources :decklists, only: :show` (id = participant id); view renders `decks/_list` in `layouts/modal`
  (`layout :modal_layout`) with Open on Moxfield.
- Modify: `app/helpers/roster_helper.rb` (`decklist_chip`, `judge_decklist`: link to the copy when
  `deck_snapshot` present, else the old link), `app/controllers/organizer/event_participants_controller.rb` (after a
  staff save with a Moxfield link and import on: `Moxfield::ImportJob.perform_later(participant)`).
- Test: `test/controllers/organizer/decklists_controller_test.rb`

- [ ] **Step 1: Failing tests:** staff of the event see the grouped list; a player of the event gets 404; staff of another
  event get 404; a staff-added player with a link enqueues the import for that participant; the roster links the copy.
- [ ] **Step 2–4:** run (FAIL), implement, run (PASS) plus `test/controllers/organizer/decklist_links_test.rb`.
- [ ] **Step 5: Commit** `Staff open the registered copy; staff entries import in the background`.

### Task 7: Player path Deck view, profile rows, account setting

**Files:**
- Modify: `app/views/play/standings/_path.html.erb` (Games · Deck switch when local `deck:` is given; Deck panel =
  art, name, commanders, mana symbols, `decks/_list`, "As registered on <date>", Open on Moxfield; no copy → the link
  with "Current version on Moxfield"), `app/views/play/standings/player.html.erb`, `app/views/leagues/standings/player.html.erb`
  (pass `deck: @player` when `@player.decklist_public?`), `app/queries/profiles/history.rb#decklist`
  (`participation.decklist_public?`), `app/views/event_participants/index.html.erb` (`decklists` per row from
  `decklist_public?`), `app/views/accounts/show.html.erb` + `AccountsController#account_params` (`:share_decklists`
  select next to show_results), `app/views/organizer/tournaments/_form.html.erb` (show_decklists only when
  `decklist_rule == "organizer"`).
- Test: `test/controllers/play/standings_deck_test.rb`, `test/system/player_path_deck_test.rb`

- [ ] **Step 1: Failing tests:** `deck tab shown after the event with sharing on`; `deck tab hidden before the event
  finishes`; `deck tab hidden with sharing off`; `guest decklist never public` (path); league final standings the same;
  profile rows follow the rule; account saves `share_decklists`; system: open a name in the final standings, switch to
  Deck, see the groups.
- [ ] **Step 2–4:** run (FAIL), implement, run (PASS) plus `test/queries/profiles/history_test.rb` if present.
- [ ] **Step 5: Commit** `Player path Deck view and the player's share setting`.

### Task 8: Rollout notice, secrets, privacy, docs

**Files:**
- Create: `app/services/decklists/rollout.rb` (`Decklists::Rollout.call -> Integer` notices sent; returns 0 when the
  `site_settings` key `decklists.rollout_done` exists; else one notification kind `decklist_public` per enrolled
  participant with an account of every event not finished and not draft/canceled (body adds the confirm sentence when
  `decklist.present? && deck_snapshot.nil?`), via one `insert_all`, then stores the key), migration
  `run_decklists_rollout` calling it (`up` only).
- Modify: `app/helpers/notifications_helper.rb` (`"decklist_public"` in group `ticket`), locales, `config/deploy.yml`
  and `config/deploy.staging.yml` (`MOXFIELD_USER_AGENT` in `env.secret`), `.kamal/secrets` and `.kamal/secrets.staging`
  (`MOXFIELD_USER_AGENT=$MOXFIELD_USER_AGENT`), `.github/workflows/deploy.yml` and `deploy-staging.yml`
  (`MOXFIELD_USER_AGENT: ${{ secrets.MOXFIELD_USER_AGENT }}` in the env blocks that hold the other secrets), privacy
  page copy (`privacy.*`: decklists read from Moxfield, public after the event unless turned off), `CLAUDE.md`
  (one Moxfield decks entry).
- Test: `test/services/decklists/rollout_test.rb`

- [ ] **Step 1: Failing tests:** `rollout notifies players of events not finished, once`; `rollout skips finished, draft
  and canceled events and guests`; `rollout adds the confirm sentence to link-only registrations`; notifications helper
  test (every kind has a group) stays green.
- [ ] **Step 2–4:** run (FAIL), implement, run (PASS).
- [ ] **Step 5: Full suite:** `bin/rails test` and `bin/rails test:system` (output to a file, read the tail),
  `bin/rubocop`, `bin/brakeman --no-pager`. Expected: all green.
- [ ] **Step 6: Commit** `Decklists rollout notice, Moxfield secret wiring, privacy and docs`.

### After the plan (not tasks for the executor)

- Show the real pages in the owner's Chrome (local server, one tab): My decks, registration, roster/Judge Center
  copy, Player path Deck view. Layout changes go in before the PR.
- The owner adds `MOXFIELD_USER_AGENT` to GitHub secrets. PR, green checks, merge on the owner's word; staging; the
  dress rehearsal on a copy of the production backup before production.
