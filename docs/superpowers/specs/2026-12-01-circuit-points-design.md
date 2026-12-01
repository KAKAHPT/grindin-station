# Circuit points the organizer sets: design

Date: 2026-12-01. Owner's decisions are marked **(owner)**; the rest are my calls and can be changed.

## Why

Circuits (paused module `circuits`) give every event the same fixed formula, `field − position + 1`, and add it on
top of what the player already had. Organizers run circuits with their own points (cEDH PT's Nationals 2026 uses
tiers by field size, points for the top 4 and the rest of the top cut, a participation point and the best 3
results). The owner wants each organizer to set that up on the circuit, starting from cEDH PT's own rules.

A defect found on the way: `Circuits::CalculatePoints` adds points every time an event finishes, and an event
finishes again after Reopen or after a result is corrected on a closed round, so its points are counted twice.

## Goals

- Each circuit has its points rules, edited by its organizer in Organizer mode → Circuits **(owner)**.
- Two modes **(owner)**:
  1. **Fixed table**: points per finishing place, one table for every event.
  2. **By event size**: tiers by number of players, each with its own table; the organizer sets the tier limits
     and the points.
- Both come pre-filled and are editable **(owner)**. Defaults are cEDH PT Nationals 2026 **(owner)**:
  | Tier | Players | 1st | 2nd–4th | Rest of the top cut |
  |---|---|---|---|---|
  | Bronze | up to 24 | 1000 | 50 | 20 |
  | Silver | 25–39 | 1000 | 100 | 40 |
  | Gold | 40 or more | 1000 | 200 | 80 |
  The fixed table's default is the Silver row (my call: the middle tier).
- **Participation point** **(owner)**: a player who played the event and got no place points gets the
  participation points (default 1). A player with place points gets those only, never both.
- **Best X results** **(owner)**: optional; when set, a player's circuit total is the sum of their X best event
  results (default 3). Blank = every event counts.
- **Split in the final**: when the final table ends in a draw (no winner), nobody gets the 1st-place points and the
  final table's players get the 2nd–4th points (cEDH PT rule: "everyone gets the 2nd-place points"). An option on
  the circuit, on by default.
- **Recalculated from scratch**: the circuit's standings are rebuilt from all its finished events whenever an event
  of it finishes (again), and when the organizer saves new rules. Reopening, correcting or changing rules never
  counts an event twice (fixes the defect).

## Non-goals

- Sharing one rules set between circuits, or keeping a history of rule changes (approach 2, not chosen).
- Bonuses other than the rows above (a separate win bonus, points per game won), tickets / invitations, or
  qualifying spots: the circuit only ranks.
- Changing Rankings (`/rankings`) or the event's own points (win/draw/loss): unrelated.

## Anti-goals

- A circuit standing that depends on how many times an event was finished.
- Points that a player cannot recompute from the circuit page: the rules are shown to players.

## Approaches

1. **Rules stored on the circuit** (chosen by the owner): one JSON column with the mode, the tiers and their rows,
   the participation points, best X and the split option; validated by a small model; standings rebuilt from it.
2. Rules in their own tables (reusable across circuits, history). More work, not asked for.
3. Only the three fixed tiers, not editable. Fails "customisable".

## Design

- **Data**: `circuits.points_rules` (jsonb, not null, default = the Nationals 2026 rules in "by size" mode).
  A rules set: `mode` (`fixed` | `by_size`), `tiers` (one tier in `fixed` mode; in `by_size` each tier has
  `min_players`, the lowest tier starting at 1), each tier with `first`, `second_to_fourth`, `rest_of_cut` points,
  plus `participation` (default 1), `best_results` (integer ≥ 1 or nil) and `split_final` (boolean).
  Existing circuits get the default rules.
- **Field size** of an event: only the players who played at least one round **(owner)**, i.e. its participants
  with a final position (the waitlist, no-shows and those who dropped before finishing a round have none). Picks
  the tier: the highest tier whose `min_players` ≤ field.
- **An event's points per player** (`Circuits::Points`, pure, no database writes):
  - final position 1 → `first` (or `second_to_fourth` when the final was split);
  - 2–4 → `second_to_fourth`, only if the event's cut has 4 or more seats, or there is no cut (then positions 2–4
    of the standings);
  - 5 to the cut size → `rest_of_cut`;
  - anyone else with a final position → `participation`;
  - no final position → nothing, and the event does not count for that player.
  - cut size: the tournament's top cut (0 = no cut), the league's cut field size.
- **Split final**: the event's last cut round's only pod has no `Win` result.
- **Standings** (`Circuits::RebuildStandings`): for every finished event in the circuit, compute the points;
  per player keep each event result, sum the best X (all if blank); write `circuit_standings` (points, events
  played) in one transaction, replacing what was there. Runs from `FinishTournamentJob` / `FinishLeagueJob`
  (instead of `UpdateStandingsJob` adding points), when the rules are saved, and when an event leaves or joins the
  circuit. `Circuits::CalculatePoints` and the unused `Circuit#update_standings!` go.
- **Organizer mode → Circuits** (existing pages under `/organizer/circuits`): the circuit's page gets a
  **Points** card: mode (two choices), the table (fixed) or tiers (by size: players from, 1st, 2nd–4th, rest of
  the cut; add/remove a tier), participation points, best results, split option, "Reset to cEDH PT defaults",
  Save. Saving rebuilds the standings and audits `circuit_rules_changed`.
- **Public circuit page** (`/circuits/:id`): under the standings, the rules in one plain block ("Bronze, up to 24
  players: 1st 1000, 2nd–4th 50, rest of the top cut 20 · 1 point for playing without a place · best 3
  results"). Standings show points and events counted.
- en/pt/es copy; organizer only for their own circuits (as today).

## Settled after the builder check (my calls, marked so the owner can change them)

- **Cut = the cut actually played**: a tournament finished without its cut ("Finish without cut") or with no cut
  has no "rest of the top cut"; positions 2–4 of its standings still get the 2nd–4th points. Leagues use the cut
  actually made (`cut_size_for_field`), not the configured size.
- **Split**: the app never records a draw on a cut table (the organizer always picks who advances), so the
  organizer **marks** a split on the circuit page, one "Split in the final" box per finished event **(owner)**,
  stored on the event (`events.split_final`). A final with no winner recorded at all also counts as a split.
  Positions 1–4 as recorded then all get the 2nd–4th points; the tournament's own results are unchanged. Applies to
  multiplayer tournaments and league finals; 1v1 finals are never treated as split. The circuit's "split" option
  still switches the rule off as a whole.
- **Ties in the circuit**: points, then the best single event result, then events counted; still equal = shared
  place (same number shown).
- **Events**: `circuit_standings` stores events played and events counted; the page shows "4 (3 count)".
- **Leagues in the old scheduled/pickup modes** get no final positions and so earn no circuit points (unchanged
  behaviour; open tables is the default mode).
- **Saving new rules** asks for confirmation ("the standings are recalculated for every event already played").
- **1v1 events** use the same rules (the module is paused; their own defaults can come later).

## Left to the builder

The JSON validation's exact error texts, the form's Stimulus for adding/removing a tier, the order of fields,
test layout.
