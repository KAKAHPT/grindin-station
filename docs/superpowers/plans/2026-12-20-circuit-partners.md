# Circuit Partners Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One slim line of organizer logos and See all on the public circuit page, opening every organizer (host and partners).

**Architecture:** A query `Circuits::Partners` turns the circuit and the events the page already lists into ordered entries (host first). `CircuitsController#show` builds it once; one partial `circuits/_partners` draws the line as a `<details>` (no JavaScript) and is rendered above `cx-row`.

**Tech Stack:** Rails 8.1, ERB, Tailwind 4 (unlayered rules at the end of `app/assets/tailwind/application.css`), Minitest + Capybara.

**Spec:** `docs/superpowers/specs/2026-12-20-circuit-partners-design.md`

## Global Constraints

- Nothing existing may break; the phone is critical (owner). With no partner the page renders exactly as before.
- en/pt/es key for key (`test/i18n_parity_test.rb`); monochrome + gold #e9d58c; no emoji; they/them.
- Partner = approved `EventOrganizer`, not suspended, user not anonymized, not the host; owner of a listed circuit event or its user on that event's Staff with role `organizer`. Plain staff users, judges, scorekeepers, casters never count.
- Events = the page's own list (`@tournaments + @leagues`, already `visible.listed`).
- Links to `/o/:handle` only while `Features.on?(:organizers)` and the user has a handle.
- At most 10 logos in the row; the open list 5 a row on computers, 1 on phones (< 640 px); no sideways scroll at 360 px.
- The spike on branch `spike/circuit-organizers` is not carried over; write fresh.
- Before pushing: `bin/rubocop`, `bin/brakeman -q --no-pager`, `bundle exec herb analyze app/views`, `bin/rails tailwindcss:build`.

## Review Focus

- A partner in several events (owner of one, staff on another): one entry, events counted once each.
- A host who is also on the Staff of their own event: still one entry, the host's.
- The circuit's owner is suspended or anonymized: the host entry still shows (the page shows the circuit), partners unaffected.
- A partner with no event still to come: ordered after those with one, by name.
- Turbo: opening See all then following a link and pressing Back shows the page sane (closed or open, never broken layout).

---

### Task 1: `Circuits::Partners` query

**Files:**
- Create: `app/queries/circuits/partners.rb`
- Test: `test/queries/circuits/partners_test.rb`

**Interfaces:**
- Produces: `Circuits::Partners.new(circuit, events)`; `#entries -> Array<Entry>` (host first, then partners ordered); `#partners -> Array<Entry>` (without host); `#any_partner? -> Boolean`.
- `Entry = Data.define(:organizer, :host, :events)` with `#name` (organizer.name), `#picture` (organizer.picture), `#handle` (organizer.user&.handle), `#next_event` (soonest event with `start_time > Time.current`, or nil).

- [ ] **Step 1: Write the failing tests** (`CircuitsPartnersTest < ActiveSupport::TestCase`; build extra organizers with `User.create!` + `EventOrganizer.create!(user:)`; events with `Tournament.create!(…, circuit:)` as in `test/controllers/circuit_final_public_test.rb`)
  - `host first even without events`: entries.first.organizer == circuit.event_organizer, `host` true, partners empty, `any_partner?` false.
  - `the owner of a circuit event is a partner`.
  - `an organizer account on the Staff with role organizer is a partner` (EventStaff role "organizer").
  - `a staff member without an organizer account is not` and `judge, scorekeeper and caster are not` (each role).
  - `a suspended organizer and a removed account are not` (`suspended_at`, `users.anonymized_at`).
  - `one entry per partner across events`: owner of A, staff on B → one entry, `events.size == 2`.
  - `the host on its own Staff stays one host entry`; `a suspended host still heads the list`.
  - `order: next event soonest, then none by name`.
  - `only the events given count` (pass a list without a canceled event; the canceled event's staff organizer is absent).
  - `fixed number of queries`: three partners with logos, `assert_queries_count` ≤ the count with one partner (no N+1).

- [ ] **Step 2: Run** `bin/rails test test/queries/circuits/partners_test.rb` — Expected: FAIL (uninitialized constant Circuits::Partners).

- [ ] **Step 3: Implement** — staff rows in one query: `EventStaff.where(event_id: ids, role: "organizer").joins(user: :event_organizer)` with the organizer filters; owners from `events.map(&:event_organizer)`; preload `EventOrganizer` with `logo_attachment: :blob, user: { avatar_attachment: :blob }`.

- [ ] **Step 4: Run** the same command — Expected: PASS.

- [ ] **Step 5: Commit** `git add app/queries/circuits/partners.rb test/queries/circuits/partners_test.rb && git commit -m "Circuits::Partners: the circuit's host and partner organizers"`

### Task 2: The line on the circuit page

**Files:**
- Create: `app/views/circuits/_partners.html.erb`
- Modify: `app/controllers/circuits_controller.rb` (`show`: `@partners = Circuits::Partners.new(@circuit, @tournaments.to_a + @leagues.to_a)` after `load_events`)
- Modify: `app/views/circuits/show.html.erb` (render the partial just before `<div class="col-span-full cx-row">` only when `@partners.any_partner?`)
- Modify: `app/assets/tailwind/application.css` (rules `.cxp*` at the end, as the spec: no box, 32 px round raised logos, host gold ring, See all / Close as plain underlined words, open list 5 / 3 / 2 / 1 columns at ≥1280 / ≥900 / ≥640 / below, logo 56 px beside role, name, profile link); remove `.cx-live` and `cx-blink` (owner: no green dot)
- Modify: `app/views/circuits/show.html.erb` also drops the standings' `[data-standings-live]` span; `lists.circuits.board.live` removed from the three locales; `test/controllers/circuits_controller_test.rb` asserts it is gone
- Modify: `config/locales/{en,pt,es}.yml` under `lists.circuits.partners`: `title` (Organizers / Organizadores / Organizadores), `summary` ("1 host · %{count} partners" with one/other), `host` (Host / Anfitrião / Anfitrión), `partner` (Partner / Parceiro / Socio), `see_all` (See all / Ver todos / Ver todos), `close` (Close / Fechar / Cerrar), `profile` (See organizer profile / Ver perfil do organizador / Ver perfil del organizador)
- Modify: `CLAUDE.md` (one line under Circuit System: "Circuit partners (owner, 2026-12-20)" with who counts, the partial, the query, the tests)
- Test: `test/controllers/circuit_partners_test.rb`, `test/system/circuit_partners_test.rb`

**Interfaces:**
- Consumes: `Circuits::Partners#entries`, `#partners`, `#any_partner?`, `Entry#name/#picture/#handle/#host`.
- Markup hooks: `details[data-circuit-partners]`, `summary` with `aria-label`, `[data-partner-logo]` per logo (`data-host` on the host), `[data-partner-card]` per organizer in the open list (`data-host` on the host), the profile link `a[data-partner-profile][href="/o/<handle>"]`.

- [ ] **Step 1: Write the failing controller tests** (`CircuitPartnersTest < ActionDispatch::IntegrationTest`)
  - `no partner: no line` → `assert_select "[data-circuit-partners]", 0` and the info card's `[data-circuit-organizer]` still there.
  - `a staff organizer shows as a partner` → one `[data-partner-logo]` per entry, host first with `data-host`, the summary text "1 host · 1 partner", a `[data-partner-profile]` link to `/o/<handle>`.
  - `the line sits before the info card` → in `response.body`, index of `data-circuit-partners` < index of `data-circuit-points`.
  - `organizers module off: no profile links` (`Features` switch as in `test/integration/launch_phase_test.rb`) → `[data-partner-profile]` 0, `[data-partner-card]` present.
  - `Portuguese texts` (`?locale=pt`) → "Organizadores", "Anfitrião", "Parceiro".
- [ ] **Step 2: Run** `bin/rails test test/controllers/circuit_partners_test.rb` — Expected: FAIL (no `[data-circuit-partners]`).
- [ ] **Step 3: Implement** the controller line, the partial, the render, the locales, the CSS; `bin/rails tailwindcss:build`.
- [ ] **Step 4: Run** the controller tests and `bin/rails test test/i18n_parity_test.rb test/controllers/circuit_final_public_test.rb test/integration/launch_phase_test.rb` — Expected: PASS.
- [ ] **Step 5: Write the system tests** (`CircuitPartnersTest < ApplicationSystemTestCase`, 3 partners + host)
  - `computer: See all opens five a row and Close shuts it` (1440 wide, host + 9 partners): list hidden, click `summary`, 10 `[data-partner-card]` in 2 rows of 5, the summary reads Close, click again, hidden.
  - `phone 390 and 360: no sideways scroll, one a row` (`document.documentElement.scrollWidth <= innerWidth`; open → every card at the same left).
  - `Back after following a card's link shows the page whole` (open, click a card, `go_back`, `[data-circuit-partners]` present and `[data-circuit-standings]` present).
- [ ] **Step 6: Run** `bin/rails test test/system/circuit_partners_test.rb test/system/circuit_page_phone_test.rb test/system/circuit_events_fold_test.rb` — Expected: PASS.
- [ ] **Step 7: Run** `bin/rubocop`, `bin/brakeman -q --no-pager`, `bundle exec herb analyze app/views` — Expected: clean.
- [ ] **Step 8: Commit** the named files: `git commit -m "Circuit page: the organizers line (host and partners)"`

## Finish

- [ ] Full unit suite `bin/rails test` (not system) — Expected: 0 failures. Then push the branch and open a PR; merge only with the 5 checks green and the owner's word; it goes to staging.
