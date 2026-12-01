# Circuit points Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Each circuit carries its own points rules (fixed table or tiers by field size, participation point, best X, split final), edited by its organizer, and its standings are rebuilt from scratch from those rules.

**Architecture:** A jsonb `circuits.points_rules` read through a `Circuits::Rules` value object; `Circuits::EventPoints` turns one finished event into points per player; `Circuits::RebuildStandings` replaces a circuit's `circuit_standings` from every finished event (best X, tie order). The finish jobs call the rebuild instead of adding points. The organizer circuit page gets a Points card; the public page shows the rules.

**Tech Stack:** Rails 8.1, Postgres jsonb, Stimulus, Minitest.

**Spec:** `docs/superpowers/specs/2026-12-01-circuit-points-design.md`

## Global Constraints

- Defaults = cEDH PT Nationals 2026: mode `by_size`; tiers Bronze `min_players 1` (1000/50/20), Silver `25` (1000/100/40), Gold `40` (1000/200/80); `participation 1`; `best_results 3`; `split_final true`. Fixed-mode default tier = Silver's numbers.
- Field size = participants with a `final_position` (played at least one round).
- A player with place points never also gets participation points.
- "Rest of the top cut" only when a cut was actually played: cut size = distinct participants seated in the event's `SingleEliminationRound` rounds (`LeagueCutRound` included, STI).
- Split = the last cut round has no current `Win` result → positions 1–4 get the 2nd–4th points; never for `one_v_one` events.
- Ties: points desc, best single event result desc, events counted desc; still equal = shared place.
- Rebuilding is idempotent: finishing, reopening, correcting or saving rules never double counts.
- Module `circuits` stays paused in production; all new routes stay inside its `constraints` block.
- en/pt/es copy, `test/i18n_parity_test.rb` stays green. Merge only with the five checks green.

## Review Focus

1. An event finished twice (Reopen → close again) leaves the circuit's points unchanged — test in Task 2.
2. A tournament finished without cut ("Finish without cut"): no rest-of-cut points, places 2–4 still paid — Task 2.
3. Rules JSON from the form with gaps (empty number, tiers out of order, duplicate `min_players`, negative points) → a validation error, never a 500 or silently wrong tier — Task 1.
4. A circuit with no finished events / an event leaving the circuit → standings rebuilt (empty or without it) — Task 2.
5. Another organizer posting rules to someone else's circuit → not found, nothing saved — Task 3.

---

### Task 1: Rules on the circuit

**Files:** Create `db/migrate/20261201120000_add_points_rules_to_circuits.rb`, `app/models/circuits/rules.rb`; Modify `app/models/circuit.rb`; Test `test/models/circuits/rules_test.rb`.

**Interfaces — Produces:**
- `circuits.points_rules` jsonb not null default `Circuits::Rules::DEFAULT` (as a JSON literal in the migration); `circuit_standings.events_counted` integer default 0 null false; `circuit_standings.best_result` decimal(10,2) default 0 null false.
- `Circuits::Rules.new(hash)` (string or symbol keys), `#mode` ("fixed"|"by_size"), `#tiers` → array of `{name:, min_players:, first:, second_to_fourth:, rest_of_cut:}` sorted by `min_players`, `#tier_for(field) -> Hash`, `#participation -> Integer`, `#best_results -> Integer|nil`, `#split_final? -> Boolean`, `#errors -> Array<String>`, `#valid?`, `#to_h`. `Circuits::Rules::DEFAULT` (frozen hash), `Circuits::Rules.default_fixed_tier`.
- `Circuit#rules -> Circuits::Rules`; `Circuit` validates rules (errors added to `:points_rules`).

- [ ] Step 1: tests — default rules: `tier_for(24)` Bronze, `tier_for(25)` Silver, `tier_for(40)` Gold, `tier_for(3)` Bronze; fixed mode `tier_for(100)` its one tier; invalid: a negative or blank number, duplicate `min_players`, `best_results 0`, unknown mode, no tier, lowest tier not starting at 1 → each `valid? == false` with an error; a circuit created without rules has the defaults.
- [ ] Step 2: run, expect NameError. Step 3: implement (integers only; `min_players` of the lowest tier forced to 1 in `fixed`). Step 4: `bin/rails db:migrate`, tests pass. Step 5: commit `Circuits: points rules stored on the circuit (cEDH PT defaults)`.

### Task 2: Points per event and the rebuild

**Files:** Create `app/services/circuits/event_points.rb`, `app/services/circuits/rebuild_standings.rb`; Modify `app/jobs/circuits/update_standings_job.rb` (`perform(circuit, _event = nil)` → `RebuildStandings.call(circuit)`), `app/models/circuit_standing.rb` (`ranked` = points, best_result, events_counted desc); Delete `app/services/circuits/calculate_points.rb`, `test/services/circuits/calculate_points_test.rb`, `Circuit#update_standings!`; Test `test/services/circuits/event_points_test.rb`, `test/services/circuits/rebuild_standings_test.rb`, rewrite `test/jobs/circuits/update_standings_job_test.rb`.

**Interfaces — Consumes:** `Circuit#rules`. **Produces:** `Circuits::EventPoints.new(event, rules).call -> Hash{player_id => Integer}` (players without a final position absent); `Circuits::RebuildStandings.call(circuit)`; finished event = tournament/league in state `finished`.

- [ ] Step 1: tests (build events with `TournamentBuilder` / fixtures, set `final_position`, seat cut rounds):
  - 30 players, top 10 played, winner → Silver: pos1 1000, pos2–4 100, pos5–10 40, pos11+ 1.
  - same with the final having only draws → pos1–4 100.
  - finished without cut → pos2–4 100, pos5+ 1 (no 40).
  - 23 players with final positions + 3 without → Bronze, the 3 absent from the hash.
  - one_v_one event with a drawn final → not a split.
  - rebuild: two events, best_results 1 → each player's best only; `events_counted` ≤ 1, `events_count` = played; ties ordered by best_result then events_counted.
  - rebuild twice → identical rows (no double count); an event moved out of the circuit → its points gone.
- [ ] Step 2: run, expect failures. Step 3: implement (rebuild in one transaction: delete the circuit's standings, insert new rows). Step 4: tests pass + `bin/rails test test/jobs test/services/circuits`. Step 5: commit `Circuits: rebuild standings from the rules (no double count)`.

### Task 3: Organizer Points card

**Files:** Modify `app/controllers/organizer/circuits_controller.rb` (new `points` action: `PATCH /organizer/circuits/:id/points`), `config/routes.rb` (member route inside the circuits constraint), `app/views/organizer/circuits/show.html.erb` (render `_points_form`), `app/models/audit_event.rb` (`circuit_rules_changed`), locales; Create `app/views/organizer/circuits/_points_form.html.erb`, `app/javascript/controllers/circuit_tiers_controller.js`; Test `test/controllers/organizer/circuits_points_test.rb`, update `test/models/audit_event_test.rb`.

**Interfaces — Consumes:** `Circuits::Rules`, `RebuildStandings.call`. Params: `circuit[points_rules][mode]`, `[tiers][][name|min_players|first|second_to_fourth|rest_of_cut]`, `[participation]`, `[best_results]` (blank = nil), `[split_final]`; a `reset=1` button restores `DEFAULT`.

- [ ] Step 1: tests — owner saves new tiers → rules stored, standings rebuilt, audit `circuit_rules_changed`; invalid → 422 with the error, nothing changed; reset → DEFAULT; other organizer → 404; form has `data-turbo-confirm` on Save; the mode switch shows one tier in fixed mode.
- [ ] Step 2–4: red, implement (layout as the approved mockup `tmp/mockups/circuit-points.html`), green. Step 5: commit `Organizer circuits: Points card`.

### Task 4: Public rules and standings

**Files:** Modify `app/views/circuits/show.html.erb`, `app/views/organizer/circuits/show.html.erb` (standings: shared places, "4 (3 count)"), locales; Create `app/helpers/circuits_helper.rb` (`circuit_rules_lines(rules) -> Array<String>`, `circuit_places(standings) -> Array<Integer>`); Test `test/helpers/circuits_helper_test.rb`, `test/controllers/circuits_controller_test.rb` (rules block present).

- [ ] Step 1: tests — default rules render three tier lines + the participation/best/split line in en and pt; `circuit_places` gives `[1, 2, 2, 4]` for a tie; page shows `data-circuit-rules`.
- [ ] Steps 2–4: red, implement, green. Step 5: full suite, rubocop, brakeman; CLAUDE.md Circuit System section; commit `Circuits: rules on the public page, shared places`; open the PR.
