# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Development Commands

- **Start development server**: `bin/dev` (uses Procfile.dev to run Rails server and Tailwind CSS watcher)
- **Rails console**: `bin/rails console`
- **Database commands**: 
  - `bin/rails db:migrate`
  - `bin/rails db:seed`
  - `bin/rails db:reset`
- **Testing**: 
  - `bin/rails test` (for unit tests)
  - `bin/rails test:system` (for system tests)
- **Seat fairness simulation**: `bin/rails "grindin:simulate[2000]"` (fails if seat fairness regresses; CI runs the same 2000)
- **Public seat report**: `RAILS_ENV=test bin/rails grindin:seat_report` regenerates `config/seat_fairness.json` (the `/fairness` page) from 2000 real tournaments run through `CreatePodsJob` and rolled back (several minutes, forks one worker per processor)
- **Code quality**:
  - `bin/rubocop` (Ruby linting with Rails Omakase configuration)
  - `bin/brakeman` (security analysis)
- **Asset compilation**: `bin/rails tailwindcss:build`
- **Backups** (run on the VPS): `bin/backup` (pg_dump of the primary DB, `umask 077`, keeps 14, optional rclone), `bin/restore <file>` (hands the tables back to `grindin_app`)
- **Docker/deploy**: `bin/docker-smoke` (builds the image and boots production; prints "docker not available" without Docker), `bin/kamal` (needs `GS_VPS_HOST`/`GS_DOMAIN` exported; CI normally deploys)

## Architecture Overview

This is a **Rails 8** tournament management system ("Grindin Station") for organizing competitive gaming tournaments (Magic: The Gathering) with Swiss and single-elimination formats. The app also supports **Leagues** (pickup play with wagers) and **Circuits** (multi-event point standings).

### Domain Hierarchy

```
Event (abstract base)
├── Tournament (Swiss + single-elimination)
└── League (pickup play with wagers)
```

### Core Domain Models

- **Event**: Base class for Tournament/League; handles rounds, event_participants, infractions, rooms
- **Tournament**: Extends Event with Swiss + single-elimination tournament logic
- **League**: Extends Event: players open their own tables of four, point wagers, top cut (see Leagues)
- **Circuit**: Container for multiple events with player standings
- **EventParticipant**: Player's registration and tracking within an event (Tournament or League)
- **Player**: A user's gaming identity (linked to User, has a unique key)
- **Round**: Supports SwissRound and SingleEliminationRound with complex pairing algorithms
- **Pod**: Tournament matches/tables of 4 players (3 for the remainder, per `uneven_field`)
- **Seating**: Links event_participants to pods with ordering
- **Result**: Match outcomes (Win, Draw, Loss, Eliminated, Advance, Penalty)
- **Infraction**: Tournament violations and penalties (MTG-style)
- **CircuitStanding**: Per-player standings within a circuit
- **EventOrganizer**: Organizer account linked to a User
- **Room**: Physical room assignment for events

### Key Business Logic

- **Swiss System**: Uses spread matching and forced pairing strategies in `app/services/tournaments/strategies/`
- **Tournament Structure**: `Tournaments::Structure.suggested` proposes swiss rounds and top cut (Top 4/10/13/16/40) by player count; the organiser can change both before the swiss
- **Scoring**: per-event points (`points_win`/`points_draw`/`points_loss`/`points_bye`, default 7/1/0/7), locked once the swiss starts
- **Fair seats**: `Tournaments::SeatAssigner` gives seat 1 to whoever had it least, then the cheapest order; ties drawn from the event seed; audited in `seatings.assigned_by`/`cost`. Within equal points, `PlayerSorter.deal` spreads players across pods by the seat they need
- **Rematch repair**: `Tournaments::RematchRepair` swaps players between pods while rematches decrease, nearest pods and closest points first; `CreatePodsJob` widens the allowed points gap (0, a draw, a win, two wins, …, any) only while rematches remain
- **Pairing modes** (M8, multiplayer only): `events.pairing_mode` `swiss` (default: round 2 spread, then top-down by points) | `power` (strict top-down every round, never spread) | `random` (seeded shuffle of the whole field, dealt by seat need as one group; rematch gap = any). Chosen in Settings, locked with the structure; `RematchRepair` and `SeatAssigner` run in every mode; `grindin:simulate` gates every mode; `Feeds::Info` exposes `pairingMode` (nil for 1v1). Spec `docs/superpowers/specs/2026-11-05-m8-pairing-modes.md`, numbers in `docs/superpowers/notes/2026-11-05-m8-pairing-modes.md`
- **Uneven field** (M11, multiplayer only): `events.uneven_field` `pods_of_three` (default) | `byes`, chosen in Settings, locked with the structure, 1v1 ignores it. Shape by r = n mod 4: r=1 → three 3s or 1 bye; r=2 → two 3s or 2 byes; r=3 → one 3 in both modes; n=5 → one 4 + 1 bye; pods of 5 removed. A bye is an `Advance` in the SwissRound worth `points_bye`, given from the bottom of the ranking to the lowest short count (pods of 3 + byes). `Tournaments::ShortPodRepair` runs after `RematchRepair` with the gap ladder `[0, draw, win]` so pods of 3 do not repeat; `grindin:simulate` gate "short pods (13 × 4): spread ≤ baseline and ≤ 1.563". `Feeds::Info` exposes `unevenField` (nil for 1v1). Spec `docs/superpowers/specs/2026-11-05-m11-uneven-field.md`, numbers in `docs/superpowers/notes/2026-11-05-m11-uneven-field.md`
- **Pod Sizing**: Pods of 4; the remainder plays pods of 3 or gets byes (`uneven_field`); never a pod of 5
- **Byes**: a bye scores `points_bye` but is not an opponent; byes do not count in opponents' win rate (OWR)
- **Spread Matching**: Serpentine pod assignment for spread-based rounds
- **Forced Pairing**: Rank-diff-based pairing with swap logic for forced rounds

### Event Formats

- `events.format`: `multiplayer` (default; pods of 4, plus pods of 3 or byes, seat fairness, cEDH tiebreakers) or `one_v_one` (tables of two). Chosen at creation, locked afterwards (`Event#format_locked_after_creation`); leagues are multiplayer only. `events.match_games` (3 = best-of-3, 1 = best-of-1) is editable until the swiss starts, like points. 1v1 points default to 3/1/0, bye 3.
- **Format select (2026-11-06)**: the tournament form has one Format select (`game_format`: Commander / cEDH = pods, any 1v1 game format = 1v1); `Organizer::TournamentsController#create` derives `format` from it. `GAME_FORMATS = commander standard pioneer modern legacy vintage pauper` ("other" dropped, rows moved to standard). `play.formats.multiplayer` reads "Commander / cEDH" (filters, eyebrows); `play.header.multiplayer` keeps "cEDH · pods of four". My tournaments cards show the cover behind the card and one Edit button into the roster; `/organizer/tournaments/:id/rounds` redirects to the latest round; the last swiss round offers "Finish without cut" (swiss → finished).
- **1v1 pairing**: `Tournaments::OneVOnePairer` (dispatched from `CreatePodsJob`): round 1 seeded shuffle; later rounds grouped by match points, seeded random inside the group, odd group pairs its last player down, last swiss round pairs top-down; `RematchRepair` with the same escalating gap; odd field → bye (`Advance`, no seating, 2-0) to the lowest-ranked player without one. Seats are a seeded coin flip (`assigned_by: "random"`); no seat fairness.
- **1v1 cut**: `Tournaments::OneVOneBracket` (from `CreateSingleEliminationPodsJob`): sizes 2/4/8/16/32, first round 1vN, 2vN-1 …, later rounds winners of pods `i` and `k+1-i`; vacant slots (short field, dropped winner) are walkovers. Names Finals / Semifinals / Quarterfinals / Round of 16 / Round of 32 (`rounds.cut_names`, en/pt). `Tournaments::Structure.suggested(n, format:)` follows MTR Appendix E for 1v1 (4 players → top 4, 5–8 → top 8, both straight single elimination with `swiss_rounds_count: 0`; with no swiss the cut may be the next power of two at or above the field, vacant slots being walkovers, and the swiss state is refused).
- **1v1 scoring**: results carry `games_won/lost/drawn`; `Results::Apply` takes `games:` (`{ winner: [w,l,d] }` or `{ games: [w,l,d] }` for a draw) and validates against `match_games` (bo3: 2-0, 2-1, 1-0-1 / 1-0-0 for a match stopped on time, draws 1-1-1 / 1-1-0 / 0-0-1; bo1: 1-0, 0-0-1); `Results::Timeout` writes `UNSCORED` (0-0-0, Advance only). Tiebreakers (MTR Appendix C): match points, opponents' match-win % (floor 0.33, byes excluded), game-win %, opponents' game-win %, then the seeded salt (`EventParticipant#rank_score`, integer). `standing_columns` → `{points, omw, gw, ogw}`.
- **1v1 pages/feeds**: no seat squares anywhere; scores next to the winner; standings columns Pts / OMW% / GW% / OGW% / Win % / W-L-D; feeds add `format`, `matchGames`, `games` per table and `omw/gw/ogw` per row (no `seats`). Multiplayer keys unchanged.
- Research and spec: `docs/superpowers/notes/2026-11-04-1v1-formats-research.md`, `docs/superpowers/specs/2026-11-04-1v1-format-design.md`.

### Launch phases (feature switches)

- **Phase 1 (2026-11-24)**: only the cEDH tournament is public. `config/features.yml` holds one boolean per module (`feed leagues circuits rankings teams one_v_one fairness organizers`): `shared` is what development and production run (all off in phase 1, except `fairness`, on since 2026-11-25), `test` turns everything on. `Features.on?(:name)` (`app/models/features.rb`, an unknown name raises) hides links and controls; `constraints(Features.constraint(:name))` in `config/routes.rb` makes a paused module's addresses answer 404 for everyone (path helpers still exist). With `one_v_one` off the Format select offers Commander / cEDH only and `Organizer::TournamentsController#create` forces it. A new route of a pausable module goes inside its `constraints` block; a new link to one is wrapped in `Features.on?`. `test/integration/launch_phase_test.rb` runs the launch set (every paused route 404, tournament pages link to nothing paused). **Admin → Modules** (`/admin/modules`, 2026-12-01): one switch per module on each site (the real site and staging have separate databases); a switch (`site_settings` `module.<name>`, read once per request into `Current.feature_switches`) wins over the file, which stays the default; `Features.switch!`, audited `module_switched`; turning off asks for confirmation; tournaments are not a module. Spec `docs/superpowers/specs/2026-12-01-module-switches-design.md`. Spec `docs/superpowers/specs/2026-11-24-launch-phase-1.md`

### Tournament State Machine

```
draft → registration_open → registration_closed → swiss → single_elimination → finished
```

States can transition to `canceled` from most states. Defined in `Tournament::TRANSITIONS`.

Closing the last round finishes the tournament on its own (`SingleEliminationRound#advance_tournament!` after the final; `SwissRound#advance_tournament!` after the last swiss round when there is no cut; with a cut the organizer clicks "Make cut"), which runs `FinishTournamentJob` (final positions, circuit points, rankings rebuild). The public standings then follow the final positions and show a trophy on the winner. **Reopen** (`PATCH /organizer/tournaments/:id/reopen`, organizer role, header button on a finished tournament): back to `single_elimination`/`swiss` via `update_columns`, final positions cleared, the last round reopened (and its snapshot discarded if swiss), audited `event_state_changed`; closing the round again finishes. A result corrected on a closed round of a finished tournament re-runs `FinishTournamentJob` (positions, win bonus) before the rebuild.

### Leagues (open tables, 2026-11-25; paused: `leagues: false`)

```
draft → registration_open → registration_closed → play → closing → closed → finals → finished
```

- **Default mode** `play_mode: open_tables` (the older `scheduled` / `pickup` modes still exist, untouched). Players open a table on the league page, others join, the 4th seat turns it into a pod that counts. Design `docs/superpowers/specs/2026-11-25-league-open-tables-design.md` (read its two addenda at the end: the owner's later changes override the text above them, and the second lists the gaps closed after an audit)
- **Registration**: `LeagueRegistrationsController` (sign up from the league page, also while in play: `League#accepts_registrations?`) and `Leagues::Leave` (removed before the start, a drop afterwards; refused at a full table still to finish). The tournament `EventParticipantsController` does not serve leagues.
- **Tables**: `league_tables` (state `waiting|filled|closed|expired|canceled`, opener, pod once full, cancel_* and correction_* fields) and `league_table_seats` (one active seat per participant, partial unique index). Services in `app/services/leagues/tables/`: `Open`, `Join` (row lock on the table; the 4th seat calls `Fill`), `Leave` (joiners), `Close` (opener), `Expire` (not full 2 h after opening, `Leagues::ExpireTablesJob` every minute), `RequestCancel` / `DecideCancel` (full table, reason required, the organizer approves), `RequestCorrection` / `ResolveCorrection`. 4 players (`League::TABLE_SIZE`); a league with `pods_of_three` (Settings, default off, 2026-12-05) lets the opener of a waiting table of exactly three start it at once (`StartWithThree` → `Fill`, a pod of three; Start with 3 on My round); one table per player at a time, optional limits per week and against the same opponent
- **Games**: every game is one pod of the league's single `LeagueGameRound`. Reporting (`LeagueTablesController#report`): "I won" (only the winner) or "It was a draw" (anyone seated); `result_confirmation` is `"none"`, so the report closes the game at once. A mistake: "Ask for a correction" on the finished game (Completed rounds tab), answered by the staff (correct or keep). A pending correction keeps a closing league from closing and blocks the cut. A full table without a result after 7 days notifies the organizer (`Leagues::FlagStaleTablesJob`), never cancels by itself
- **Scoring** `Scoring::PointWager`: everyone starts at `starting_points` (default 1000); each game, in the order it finished, every player stakes `wager_percentage` of their score (whole points) and the winner takes the pot; a draw splits it or the stakes are lost (`draw_rule` `split|lost`). `Leagues::SettlePod` runs from `Results::Apply`
- **Lifecycle** `Leagues::Lifecycle` (`Organizer::LeaguesController#transition`): `start`, `close` (no new tables; full ones play on, the league is `closed` with the last result), `reopen`, `make_cut` (top 16 → final, or top 4, from `League#cut_field`: the standings' players with `min_games_for_cut` games, default 10), `finish`. Cut rounds are `LeagueCutRound`s: a seated winner reports "I won" on the league page (`LeagueCutPodsController`, applied at once), the organizer can correct a table and closes each round (`close_cut_round`); closing the final finishes the league (`Leagues::FinishLeagueJob`)
- **Player path (2026-12-05)**: a name in the league Standings opens the same Player path dialog as a tournament's final standings (`GET /leagues/:id/standings/:participant_id`, `LeaguePlayersController`, `leagues/standings/player`; place, score, W-L-D, win rate, then one step per game from `PlayPlayerPath`); the dialog and the path are shared partials (`shared/_player_path_dialog`, `play/standings/_path`)
- **Judge calls (2026-12-05)**: with the league's Judge Center on (`judge_center_enabled`, Settings, default on) a seated player calls a judge from the table's live counter (`POST /leagues/:id/tables/:id/judge`, one open call per pod); `JudgeCalls::Open` notifies the organizer and the league's judges (the notification opens the Judge Center). The league's Judge Center is the tournaments' one as a tab of `/organizer/leagues/:id` (`?tab=judge`, organizer and judge; `organizer/judge_calls/_center` shared with `/organizer/tournaments/:id/judge_calls`): the same `Organizer::JudgeCallsController` actions under `/organizer/leagues/:league_id/judge_calls` (take, assign, stopwatch, give time, resolve, bell), penalties and ±5 min per table (`PodsController#extra_time`, `InfractionsController`, both through `OrganizerController#staffed_event`; `role_event` reads `league_id` too). `JudgeCalls::Desk` lists a league's tables in play (its games, then the cut round's tables) and each game's end from its own Start round (`Desk#ends_at`); a game's table is named by its game ("Game 12", `JudgeCenterHelper#judge_table_name`). Every other tab shows a red "N judge calls waiting" note. A league call refreshes the league page (`(league, :tables)`) instead of the tournament pod broadcasts
- **Pages**: `/leagues/:id` tabs About · Tables · My round · Games (was Completed rounds) · Standings (`?tab=tables|mine|played|standings`), live through `turbo_stream_from league, :tables`; the viewer's picture, place, record and win rate beside the tabs. On phones (< 640 px) the tabs fold into one button with the open tab's name that opens them as a menu from the left (`shared/tabs` local `drawer: true` → `shared/_tabs_drawer`, Stimulus `menu`) and the page box under the tabs goes away (the tab's cards sit straight on the background); wider screens keep the folder tabs. `/organizer/leagues/:id`: state and step buttons, correction requests, cancellation requests, unfinished tables, cut tables, Details. Only organizer accounts create and manage leagues

### Circuit System (points rules 2026-12-01)

- Circuits contain multiple events (Tournaments/Leagues) of one organizer
- **Points rules per circuit** (`circuits.points_rules` jsonb, read through `Circuits::Rules`; defaults = cEDH PT Nationals 2026): mode `by_size` (tiers by players who played: Bronze from 1 → 1000 / 50 / 20, Silver from 25 → 1000 / 100 / 40, Gold from 40 → 1000 / 200 / 80 for 1st / 2nd–4th / rest of the top cut) or `fixed` (one table); `participation` (default 1) only for players without place points; `best_results` (default 3, blank = all); `split_final`
- `Circuits::EventPoints` (one finished event → points per player; "rest of the cut" only when a cut was played = players seated in its `SingleEliminationRound`/`LeagueCutRound`s; a cut table's winner is an `Advance`; split = `events.split_final` marked by the organizer on the circuit page, or a final with no winner; never in 1v1) and `Circuits::RebuildStandings` (replaces the circuit's `circuit_standings` from every finished event: `points`, `events_count` played, `events_counted`, `best_result`). Runs from `FinishTournamentJob`/`FinishLeagueJob` (via `Circuits::UpdateStandingsJob`), when a finished event joins or leaves a circuit, and when the organizer saves rules or a split: never double counts
- Organizer circuit page: the Requests card (always shown; closed circuits say how to open them), then the organizer's own events as one list (tier, date, registered, state, Edit, Remove from circuit = `DELETE /organizer/circuits/:id/events/:event_id`), then the Points card, then the standings; "Add existing event" in the header lists the organizer's own events not in the circuit (`Circuit#addable_events`, canceled left out) and `POST /organizer/circuits/:id/events` (`Organizer::CircuitEventsController`) joins one through `Circuits::Join`, moving it from another of their circuits. Points card (`PATCH /organizer/circuits/:id/points`, `reset=1` back to the defaults; `PATCH …/split` per finished event), audited `circuit_rules_changed`; public page and the organizer Points card show the rules as one card per tier (name in the tier colour, the field it covers, then rows 1st / 2nd–4th / rest of the cut with their points, like cedhpt.com's Event tiers; on the public page the card sits above the standings), plus pills for participation, best results and the split (`circuits/_points_chart`, `CircuitsHelper#circuit_tier_cards`, `#circuit_rules_pills`), and "4 (3 count)"
- `CircuitStanding.ranked`: points, then best_result, then events_counted, then `tiebreak` (bigint[], `Circuits::SeatTiebreak`: swiss tables played in seat 4, 3, 2, 1, swiss tables won from seat 4, 3, 2, 1, then a fixed draw per circuit and player; multiplayer swiss rounds only), so every player has their own place 1, 2, 3…; the rules card ends with a Ties note (`lists.circuits.rules.ties`). Spec `docs/superpowers/specs/2026-12-01-circuit-points-design.md`

### Rankings (M13)

- **Tables**: `ranking_contributions` (one row per player and finished event: season, `format` = the play pool (`Event#play`, M15), organizer, country/team from the player's account, field, wins/draws/byes/losses, cut/top-4/win flags, `points`, `invitational_points`) and `elo_ratings` (per player, season and `play`, `season` nil = all time: rating, peak, games, wins, previous_rating; unique `[player_id, season, play]`). Spec `docs/superpowers/specs/2026-11-05-m13-rankings-and-event-filters.md`
- **Services** (`app/services/rankings/`): `Points` (formula), `Contributions` (an event's rows), `Duels` (a pod's Elo duels), `Elo` (calculator), `Rebuild` (deletes and reinserts every contribution, replays Elo once per (season, play) and per (all time, play) over that pool's events; one transaction, advisory lock), `RebuildJob` (`app/jobs/rankings/`); `Rankings::Board` (`app/queries/rankings/`) reads the `/rankings` tables
- **Points**: per game in the Swiss rounds (and league pods) only: win 3, draw 1, loss 0, bye 1 (a penalty is a loss, a 1v1 match is one game); bonuses cut +5, top 4 +5, win +10 (tournaments only); × field factor (≤16 ×1, ≤32 ×1.25, ≤64 ×1.5, more ×2; waitlist excluded). Losses never subtract
- **Elo**: start 1500, K 32, provisional under 10 games; a pod is its pairs as duels (winner 1 against each, the others 0.5 among themselves, all-draw = draws), updated simultaneously from the ratings before the pod; cut rounds never rated; games and wins count pods. **Per play pool (M15 D6)**: `multiplayer` (cEDH pods) and each 1v1 game format are rated separately; the Leaderboard always shows one pool (`play` defaults to `multiplayer` there, chip always shown, ✕ back to multiplayer, no "All formats"; strip counts the listed rows); team average ratings read the `play` filter's pool, multiplayer under All formats. Other filters choose who is listed, never change a rating
- **Teams**: `users.team`; team points = the five best contributions (ranking points + 15 × top cuts + 30 × wins, `Board::CUT_BONUS`/`WIN_BONUS`)
- **Seasons** = calendar year of the event start; only finished events count
- **Rebuild**: `bin/rails rankings:rebuild`; nightly 05:00 (`config/recurring.yml`); `RebuildJob.schedule!` (event finished, result applied, tier changed) debounced: one run 5 min later, cache key `rankings:rebuild:scheduled`, immediate on adapters without delays
- **`/rankings`** params: `tab=points|elo|teams`, `season` (year or `all`, default the current one), `country`, `organizer` (handle), `play` (one of `Event::PLAYS`: `multiplayer standard pioneer modern legacy vintage pauper`, labels `play_label`; Points/Teams default All formats, Leaderboard `multiplayer`), `team`, `q`, `sort` (points tab: `events|wins|top_cuts|conversion`), `all=1` (beyond 20 rows). `shared/_filter_bar` (search, segment links, selects submitting on change via `submit-on-change`) + `shared/_filter_chips` (✕ per filter, Clear all); each tab's "How is … calculated?" opens a `<dialog>` (`dialog` controller; ✕, Escape, backdrop)
- **Tiers** (admin-only, never public): `events.tier` `none|bronze|silver|gold|platinum` (× 0/1/1.5/2/3 → `invitational_points`), set on `/admin/events`; `/admin/invitational` (season leaderboard + audited CSV)
- **Events**: `events.country` (ISO 2, Settings, defaults to the organizer's); one entry per player and event (unique partial index + `Registrations::AlreadyEnrolled`); guests get `players.guest_name`, distinct within the event, blank = "Manual player N"

### Feed (2026-11-06)

- `posts` (author `user`, `event`, `kind` report|note|result, `body` ≤ 1000, `likes_count`, `reports_count`, `hidden`), `post_likes` and `post_reports` (one per person each). `/feed` (`PostsController`, public layout; `?circuit=<id>` narrows to one circuit's events) lists visible posts newest first, 20 per page, with a folded composer ("Post about an event": finished events the viewer played or organizes, `Post.postable_events_for`). The event's organizer posts `note`s; `Tournaments::FinishTournamentJob#post_result` writes one `result` post per finish (`feed.result_body`). Likes toggle (`POST /feed/posts/:id/like`); reports (`POST …/report`, never on own posts) hide a post at `Post::REPORTS_TO_HIDE` (3) until an admin keeps or removes it on `/admin/feed` (audited `post_kept` / `post_removed`). Removal: author, the event's organizer, admins. `Post::BLOCKED_WORDS` refuses plain insults (pt/en/es); 5 posts per 10 min per IP. Community rules under `feed.policy` shown on the page. Circuit pages show their last 3 visible posts with "See all". Filters live in `Posts::Feed` (`app/queries/posts/`): scope everyone|following (account default `users.feed_scope`, `follows` table, Follow buttons on `/p/:handle` and `/o/:handle`), `play`, `organizer` (handle), `event` (links only), `mine` (events the viewer played/organizes), `mentions` (@handle), `sort` new|top (likes, last 7 days). **Pause**: `/admin/feed` "Pause feed" (`SiteSetting` key `feed_paused`, audited `feed_paused`) shows a notice instead of the list and refuses posts/likes/reports. The visitors' default page (no filters, page 1) is a 30 s fragment cache. Load test 2026-11-06 (dev server, Mac): 10 events' pairings at 100 concurrent clients ≈ 60 req/s total, p50 1.6 s, 0 failures; /feed 50 concurrent ≈ 74 req/s uncached.

### Infraction System (MTG-style)

Infractions have a hierarchical enum structure:
- **kind**: `game_play_errors` (200), `tournament_errors` (300), `unsporting_conduct` (400)
- **category**: Subcategories must match their parent kind (e.g., `missed_trigger` 201 requires `game_play_errors` 200)
- **penalty**: `warning` (0), `game_loss` (1), `match_loss` (2), `disqualification` (3), `priority_skip` (4)
- Auto-creates associated `Penalty` results for match_loss/disqualification infractions
- Each infraction can reference an `event` or a `pod` (or both)

### Scoring & Wagers

- **Match Points**: wins, draws, losses and byes times the event's points
- **Rank Score**: top cut advancements, then match points, then the fixed tiebreakers in order: opponents' win rate (each opponent floored at a draw), opponents beaten, unique opponents, and last a seeded salt (`tiebreak_salt`, from the event seed)
- **League scores (wagers)**: see Leagues (`Scoring::PointWager`)

### Authentication & Authorization

- Rails 8 built-in authentication (removed Devise)
- Session-based authentication via `Session` model
- Sign in with Google/Discord via OmniAuth (`config/initializers/omniauth.rb`, `Identity` model/`identities` table, `Accounts::ConnectIdentity`); needs `GOOGLE_CLIENT_ID/SECRET`, `DISCORD_CLIENT_ID/SECRET` (buttons hidden when unset); since 2026-12-05 a provider-verified e-mail links to the account that already uses it and signs in (an account never confirmed is confirmed and its password voided, `password_set: false`, since whoever opened it may not own the mailbox); an unverified provider e-mail never creates or links a user
- `/account` (profile, handle, visibility `public|participants|private`, team (30 chars, shown as a tag next to the name), avatar via Active Storage, needs libvips; delete = `Accounts::Anonymize`, "Removed player")
- **Public profile (M12)** `/p/:handle`: header (avatar, name + team tag, handle, country, bio; on phones Follow sits at the header's right edge under the name; the follower counts sit in the header's bottom-right corner, on the Organizer page row (`[data-profile-foot]`)), band from `Profiles::Summary` (events, top cuts, W-L-D = games won, lost and drawn (`record`, one row of five cells on phones too, the W-L-D cell wider; owner, 2026-12-05), win rate = wins ÷ games, conversion = cuts ÷ events, "–" without a denominator; achievements wins / top 4 / top cuts as gold / silver / bronze tiles (`.pf-ach`; on phones the mark stays beside the number, label under it on one line so the three tiles stay the same height); the page starts 48 px under the top bar (`pt-8` on `[data-profile-page]` plus the layout's `pt-4`); events per month = one dot per event in the 12 months up to the newest, coloured by result; six most played commanders, the first as a band with its card art, the others as round arts; the event rows carry the same gold/silver/bronze mark: fine-line trophy, medal with laurels, plain medal, drawn by `ProfileMarksHelper`; a partner pair shows one partner per line in the band and the Commander column)., then search + year + season filters and a sortable table (date desc default, event, result) of finished events with a "+" detail row (record, win rate, seats taken, seat 1 share, seat per round). `profile_events_controller` (Stimulus) filters, sorts, shows 6 rows until "Show all" and recomputes the band from the matching rows with the same figures; without JavaScript the server-rendered table and totals stay. Commander art: `CommanderArt` (`commander_arts`, one row per typed name, squished + downcased) filled by `Commanders::LookupArtJob` through `Commanders::ScryfallArt` (Scryfall search `is:commander`, EDHREC order, partners split on `/ + &` and kept together); names not found show initials and are retried after 30 days; the images are hotlinked from cards.scryfall.io (privacy page lists Scryfall)
- **E-mail confirmation (2026-11-07)**: the public sign-up creates an unconfirmed account (`users.confirmed_at` nil via `User#needs_confirmation`; the column default confirms every other creation: OAuth, organizer-added, fixtures, existing rows), sends `ConfirmationsMailer#confirm` (`generates_token_for :email_confirmation`, 2 days, voided by an e-mail change) and starts no session; `GET /confirmations/:token` confirms and signs in; `SessionsController#create` refuses an unconfirmed account (`flash.alert.confirm_first`); `/confirmations/new` resends (5 per e-mail / 20 per IP per 10 min); a password reset also confirms (the mail proved the mailbox). Audit `email_confirmed`, `confirmation_resent`. Preview at `/rails/mailers/confirmations_mailer/confirm`
- **E-mail change confirmation (2026-11-07)**: changing the e-mail on `/account` (current password required) stores it in `users.unconfirmed_email` and mails `ConfirmationsMailer#change` to the new address (`generates_token_for :email_change`, 2 days); the link (`GET /confirmations/:token`) applies it (`User#apply_email_change!`, refused if taken meanwhile), audits `email_changed`, resets the sessions. Until then the old address signs in; the account page shows the pending address
- **Player key**: `players.key` is an opaque random id (`Player.new_key`, `p-…`; guests `guest-…`, removed accounts `removed-…`), never derived from the e-mail or name (the old MD5 keys were rotated by migration 20261107200000)
- Password reset functionality with `PasswordsMailer`
- `EventOrganizer` namespace for tournament management functions
- **Site admin (M9)**: `users.admin` (never in strong params; only `bin/rails "grindin:admin[email]"` / `grindin:admin:revoke[email]`); `Admin::BaseController` answers 404 to non-admins; `/admin` (Overview: people/events counts, 12-week and 12-month sparklines, tournament-day health per ongoing event, errors summary, recent audit), `/admin/audit` (filters action/user/event/dates, 50 per page), `/admin/errors` (unresolved groups by fingerprint + Resolve, CSP reports 30 d, rate limits 7 d; `/admin/errors/:fingerprint`), `/admin/events` (filters q/state/play/tier/organizer, play = `Event::PLAYS` via `Event.with_play`, Featured toggle, tier), `/admin/invitational` (M13, + `export.csv`), `/admin/organizers` (M13: waiting-list signups Pending/Approved/Declined with search; Approve needs an account with that e-mail, creates the `EventOrganizer`, audits and e-mails; Decline; Revoke only without events or circuits). Read-only otherwise; the topbar shows an "Admin" chip to admins
- **JARVIS summary**: `GET /api/v1/admin/summary` (`Api::V1::AdminSummaryController`, `Admin::Summary`): read-only JSON of totals, 12 weekly buckets (accounts, waiting-list requests), the last 100 requests, 50 accounts (no e-mail, removed accounts left out) and 50 tournaments, for the operator's desktop assistant. `Authorization: Bearer` = `ENV["JARVIS_API_TOKEN"]` (secure_compare); unset/blank/under 32 chars → 404, wrong token → 401; no session or CSRF, `Cache-Control: no-store`, 30/min per IP. Optional secret in `config/deploy.yml`, `.kamal/secrets`, the deploy workflow
- **Audit log**: `audit_events` written by `Audit.record(action, actor:, subject:, event:, **data)` (actions in `AuditEvent::ACTIONS`; never raises; savepoint so a failed insert cannot poison the caller's transaction) from the controllers/services that know the actor (sign-ins and failures, sign-ups, OAuth, password/e-mail changes, account deletion, identities, staff, result corrections on closed rounds, round close/undo, drops, event state changes, infractions, featured, tier changes, organizer approvals/declines/revokes, admin grants, data exports); `rate_limited` from the `rate_limit.action_controller` subscriber, one row per ip+action per minute. `Current` carries `ip_address`, `request_id`, `request_path`
- **Errors**: `ErrorRecorder` subscribed to `Rails.error` (not in test) writes `error_events` (fingerprint = class + first app frame; `source` request/job/other; resolve sets `resolved_at`); `POST /csp-reports` stores `csp_reports` (64 KB cap, fields cut at 2048). `Admin::TrimJob` nightly 04:30 keeps audit 12 months, errors 90 days, CSP 30 days
- **Uploads**: only through the signed-in forms. `config/routes.rb` answers 404 to Active Storage's `POST /rails/active_storage/direct_uploads` and `PUT /rails/active_storage/disk/:encoded_token` (drawn before the engine's routes; the GET routes serving blobs and variants are untouched); `Admin::PurgeUnattachedBlobsJob` nightly 04:45 purges unattached blobs older than a day; kamal-proxy refuses request bodies over 10 MB (`proxy.buffering.max_request_body` in `config/deploy.yml`)
- `Current` concern for request-scoped state
- Content security policy (`config/initializers/content_security_policy.rb`) is **enforced** in test and production (report-only in development, where web-console injects inline scripts): per-response nonce on the importmap/module scripts, a hash for the font-swap `onload` in `_phone_head`, inline styles allowed (Tailwind/Turbo). `Permissions-Policy` header set in `config/initializers/permissions_policy.rb`. `test/system/content_security_policy_test.rb` fails on any console violation on the landing, play and organizer round pages
- Security round 2026-11-07 (Claude Security scan, 19 findings fixed): the organizer role is never self-granted at sign-up (admin approval only); `swiss_rounds_count` ≤ `Tournament::MAX_SWISS_ROUNDS` (20); the Organizer mode link takes nothing from the request (since 2026-12-04 it always opens the dashboard `/organizer`, from public pages and from inside Organizer mode; it no longer jumps to an event's organizer page or back to its public twin); the deploy requires `SSH_KNOWN_HOSTS` (no `ssh-keyscan`); the Add player lookup matches a full e-mail only and hides private profiles in name mode; a password reset also unlinks OAuth identities; self-registration needs a player, is refused outside `registration_open` and is rate-limited; the rounds feed has no seeds while standings are hidden; Follow and team invitations cannot resolve hidden profiles; staff tooltips show the player id, anonymising rotates `players.key`; the recorded request path hides the reset token; SMTP STARTTLS is mandatory; the teams migration no longer backfills ownership from the free-text tag

### Frontend Stack

- **Hotwire**: Turbo + Stimulus for reactive UI
- **Tailwind CSS 4**: With Flowbite components (@tailwindcss/forms, @tailwindcss/typography, @tailwindcss/container-queries)
- **Importmap**: JavaScript module management
- **Herb**: ERB template engine with JSX-like syntax support (includes `reactionview` gem for validation)
- **Icons**: local SVG sprite (`app/assets/images/icons.svg`, `icon` helper); no icon CDN
- **Flowbite**: organizer entry point only (importmap `preload: "organizer"`); public pages ship none
- **Turbo Streams**: live updates (see Background Jobs)
- **Design (M7, one design everywhere)**: palette A dark only (tokens in `app/assets/tailwind/application.css`), Sora + Manrope. Pieces: `shared/_mark` (the S-gear mark; rotates only in the top bar and the event-header corner, honours reduced motion; `mark.svg` favicon), `shared/_topbar` (every layout: nav Events · Rankings · About, EN/PT/ES switch, account / Organizer mode), `shared/_event_header` (`evhead`, locals `event:`, `eyebrow:`, `title:`, `line:`, `actions:`), `shared/_tabs` (organizer tournament tabs), `card` + `card-title` (dark title band), `ctable` and the darker `th`, `seg`, `tab`, `.field`, `button_classes(kind = :secondary, extra = nil, size: :md)`, `desk_chip`, `event_state_chip`, event tickets (`shared/_event_ticket`, rendered directly by `pages/home` for Upcoming, via `shared/_ticket_grid` on `/events`, `/tournaments`, `/leagues`, circuits; the landing's Featured use `shared/_featured_ticket`), the `.lp-tex` texture (grain + hairline grid + soft accent light) on the landing cards. Trophy = grey line icon; no emoji, no Flowbite purple/orange, no `gray-`/`dark:` classes (`grep -rnE "purple|orange-700|dark:|gray-" app/views` stays 0)
- **Picture size limits in the browser (2026-12-04)**: `shared/_file_field` (every file input, also `ModalFormBuilder#file_field`) takes `max_bytes:` (default 4 MB = banners and covers; avatars and organizer logos pass 2 MB). `file_field_controller.js` refuses a bigger file at once: it empties the field (never sent) and opens a centred dialog with the size and the limit. Before, a file over 10 MB hit kamal-proxy's `max_request_body` and got its bare 413 page. A `<dialog>` with the `card` class needs `m-auto` (Tailwind preflight sets `margin: 0`, which sticks it to the top corner) and `backdrop:bg-black/60`, as the judge call, Drop, file and league table dialogs have
- **Lighter event tickets (2026-12-05)**: `.lp-evr` (events, my events, the landing) re-sets its surface/line greys a few steps lighter (#383e46, stub #424952) so tickets stand off the lighter page (owner's trial); `test/system/event_tickets_contrast_test.rb`
- **Organizer fields (2026-12-05)**: on every organizer page (`.org-soft`: tournament and league settings, staff, admin) a `.field-input` / `.file-field` is light, almost white (#eef0f2) with dark grey text (#2b3036), owner's request; the public decklist field (`.card-soft`) stays grey. `test/system/organizer_fields_test.rb`
- **Phone standings (2026-12-05)**: in the narrow play column (below the `@lg` container, 32rem) a multiplayer standings table is fixed-layout with narrow number columns and shows Rank, Player, Pts, Win % and a "+" per row (`[data-standing-more]`, `row-expander` controller) that opens the row below (`tr[data-standing-detail]`, colspan exactly the 6 phone columns or it adds empty columns) with OWP, W-L-D and, when on, Beaten and Unique, as on the profile (owner, 2026-12-05); OWP, Beaten and Unique are columns from 32rem up and in the modal; the stripes count players, not detail rows (`:nth-child(odd of :not([data-standing-detail]))`); a multiplayer table has no W-L-D column at all (owner, 2026-12-05; 1v1 keeps it); the player name is cut with an ellipsis so the You chip stays in view and nothing scrolls sideways. The opponents' win rate column is labelled OWP (was OWR); 1v1 tables are unchanged
- **League page round (2026-12-05)**: under the tabs a gradient from the open tab's grey (#353a41) darkening downwards, the open tab ending in the same grey; About/Tables boxes #464b51; the Leave button soft orange (`[data-league-leave]`); league pod rows (`.league-page .game-card ol > li`) light grey stripes (#a7aeb6 / #98a0a9) with dark text, set through their own `--color-ink/muted/accent/line/surface-raised`, winner row light green; league standings in the tournament standings' colours (card #464b51, white 0.08 / 0.02 stripes, white text), names and score bold, the player search above the card at its right; "I won" / "It was a draw" two equal buttons with a 24 px gap. My round's "Road so far" (`leagues.tables.my_games`) is the Player path without its head (`leagues/standings/_path`, `head: false`), latest game first, scrolling in its own box (`[data-path-scroll]`, no paging, owner's choice); league paths list the latest game first in the dialog too. `test/system/league_page_look_test.rb` (colours read with `SeenColour`, test/support)
- **Event page round (2026-12-05)**: the public event boxes (About, Registration, You) #464b51 under a dark title band (#262b31), the Organizer box #4d5359, the About's text lighter; "Waiting for pairings" #464b51; public standings and pairing pods a step lighter (card #464b51, white 0.08 / 0.02 stripes), pods with a 1 px rgb(255 255 255 / 0.18) edge (the TV screen keeps its look); the play layout is a full-height column so a short page keeps the footer at the bottom. A name in a running tournament's standings opens the Player path too (from the first round, not only at the end): closed rounds, the round being played as Playing, and the current place (`Feeds::Standings.ranked` order). The public standings have no movement column (only the organizer roster shows the arrows); Rank hugs its content (`w-px` from 32rem up and in the modal, `w-12` on a phone so RANK fits) and the name has a small start padding, so it sits close to the rank; the winner's trophy follows the name in a light yellow (#e9d58c). The Player path dialog (`player_path_controller`) locks the page behind while open (`html.path-open`, `overscroll-behavior: contain`, and the body pinned `position: fixed` at the reader's scroll, put back on close, for iPhones), its × has a tap area 10 px past the circle, is closed and emptied on `turbo:before-cache` (a restored snapshot showed it open but not modal, under the standings) and closes any such non-modal dialog on connect; its colours a step lighter (surface #30353b, raised #3a4047). The profile's search, year and season filters (`[data-profile-tools]`) take the filter bars' raised grey (#31363c). In Organizer mode a tournament's and a league desk's tabs use `shared/tabs` `drawer: true` too (one button with the open tab's name, the tabs as a menu from the left on phones). `test/system/organizer_tabs_drawer_test.rb` `test/system/event_page_boxes_test.rb`, `test/controllers/play/standings_player_test.rb`
- **Organizer dashboard on phones (2026-12-05)**: Up next and its rows sit in `grid-cols-1` grids (minmax(0, 1fr)), so a long event name is cut short and the cards and their "Manage ›" stay inside the screen. `test/system/organizer_dashboard_phone_test.rb`
- **My table colours (2026-12-05)**: the head (round, state, table number) #2f343a, one tone below the seats' grey instead of the pairing tables' #262b31 band; a thin light grey edge (#6b737d) around the card; the Open clock button (`[data-open-clock]`, shared/live_counter) on a lighter grey gradient (#41474f → #373d44). `test/system/my_table_colours_test.rb` Call a judge on My table (play/tables/_judge_button) is a small centred pill in a muted orange (rgb(251 146 60 / 0.6)) well below Open clock, and it (and the live counter's) shows only once the round has started (`round.started?`); a standing call's notice still shows.
- **Relief look (2026-12-04)**: unlayered rules at the end of `application.css` give the organizer/circuit heroes (`hero-relief`), the circuit points card (joined under the hero, tier cards in 3D, centred), the circuit standings, list banners (`.evb`) and tickets (`.lp-evr`) a borderless raised look; event tickets tilt towards the mouse (`tilt_controller.js`, fine pointer only, off with reduced motion); featured circuits on the landing get a light sweep. Pairing pods (`[data-pairing-table]`), the public standings card (`[data-standings-card]`) and league standings (`[data-league-standings]`) share the band colour `--pod-band` #262b31, a lighter card and clearer alternating rows; a winner's pod row is soft green with a green left bar. The league page (`.league-page` on its tab page) uses the same cards, raised folder tabs and a background darkening downwards. The final standings' Player path dialog uses the profile head and stats strip, 3D round cards and the result word (Win / Loss / Draw) in a subtle result colour (faces dropped 2026-12-04, owner's decision); its four numbers never wrap (W-L-D on one line), and a player who missed the cut gets no step for the cut round (their table-less Eliminated is not a game, not a bye: `PlayPlayerPath`)
- **Standings search**: `/t/:slug/standings` and the league Standings tab (public and organizer) take `?q=` (search box via `shared/_filter_bar`, `StandingsSearchHelper`: case- and accent-insensitive name match, every row keeps its real place); league standings show 20 places a page
- **Public event nav on phones (2026-12-05)**: under 640 px the event pages (Event · Pairings · Standings · My table) fold into one button with the open page's name that opens them as a menu from the left (`shared/_tabs_drawer`, the same drawer as the league tabs; the nav keeps `data-play-nav`), with My table beside it for an enrolled player. Standings sit in a framed card on phones too. Every sideways-scrolling table (`.overflow-x-auto`) has `overscroll-behavior-x: none`, so on a phone it cannot be dragged past its edges
- **Lighter look (2026-12-05)**: page background #25292e (also the feed), lighter filter bars, `.card-soft` public boxes (#343a41, the Organizer box #3d434b), `.org-soft` organizer tokens and boxes, form fields #3a4048 in organizer forms, public boxes and feed composers, alternating roster rows (tournament desk and league Players), darker full site footer on event pages too. All unlayered rules at the end of `application.css`
- **Layouts**: `application` (organizer, lists, account), `play` (public event pages `/t/:slug/...`), `public` (landing, profiles), `auth` (sign in/up, forgot/reset: one centred card); also `modal` / `modal_page` (Turbo-frame modals and their full-page fallback), `print` (A4 pairings and slips), `timer` (full-screen round clock)
- **Languages**: `config/locales/{en,pt,es}.yml`; everyone enters in English (the browser's Accept-Language is not followed, owner's decision 2026-11-24); `POST /locale` stores the `locale` cookie and returns to the page (`?locale=` still overrides and updates it); `test/i18n_parity_test.rb` keeps the three files key for key; `SeoHelper#seo_links` (application, play, public layouts) lists the three languages as `?locale=` alternates (hreflang, x-default = English) and the page's canonical address, keeping only `page tab round filter`; `event_structured_data` (schema.org Event JSON-LD on `/t/:slug`, none while `date_tba`) and `home_structured_data` (WebSite on the landing); the application layout now shows `content_for :title`/`:description` (titles under `seo.*`)

### Tournament Day

- **Play namespace** (`Play::`, `/t/:slug/...`): player-facing `me` (table), report/confirm/contest per pod, judge calls, round timer
- **Staff roles**: `event_staff` (`organizer`/`judge`/`scorekeeper`); gate actions with `allow_roles` in `Organizer::OrganizerController`
- **Helpers**: `PaletteHelper` (palette A buttons, chips, seat squares; dark only), `RosterHelper` (roster desk counters and rows)
- **Stimulus**: `pod_result` (tap a row to pick the winner, then confirm), `row_expander` (expandable roster stats)
- **Live counter (2026-12-05)**: `shared/_live_counter` + Stimulus `live_counter`: an Open clock button on My table (tournament pods, not 1v1) and on the league My round table opens a full-screen dialog with four life totals in seat order (lives and open state in sessionStorage per pod), the round clock (then the pod's extra time, then time's up), Call a judge (Judge Center on) and the result from the centre mark (the table's own report forms; the sheet also has Back and Close the clock). The centre mark is always a button: with nothing to report its sheet still offers Close the clock (owner, 2026-12-05). The counter opens only from its button: `turbo:visit` (a link, the back gesture) and `pagehide` (a reload) forget the open state and `turbo:before-cache` closes it in the snapshot, so returning to My table never reopens it; the counter's own forms (judge, start clock) set `keepOpen` on `turbo:submit-start` and it stays open across their redirect; a live redraw of the table (stream replace) reopens it. League tables: no time until a player presses Start round (`league.round_minutes`, per-table clock). Setting `live_counter_enabled` (events column, default true) on the tournament and league Settings; off = no counter (leagues keep a plain Start round button)
- **Judge Center search**: a search box above the tables (`pod_filter` Stimulus, by player name or table number); resolved calls show green in the history
- **Printing**: `GET /organizer/{tournaments,leagues}/:id/rounds/:id/print` (12 pods per A4) and `/slips` (6 QR slips per A4)
- **Export (M10)**: `GET /organizer/{tournaments,leagues}/:id/export/{players,melee,standings,rounds}.csv` and, for tournaments, `export/pairings?round=N` and `export/sheet` (print layout: player list, one block per closed round, final standings). Organizer + scorekeeper only; every download audited `data_exported`. CSV POROs in `app/services/exports/` (`Exports::Players` = EventLink invite list, one e-mail or name per line, no header; `Melee` = `Email,FirstName,LastName,WizardsAccountDisplayName`; `Standings`; `Rounds` long format; `Pairings` = TopDeck `Table,Player1..5`), UTF-8 BOM + CRLF via `Exports::CsvFile`. `players.wizards_email` (set at `/account`, staff-only) → `Player#reporting_email` falls back to the sign-in e-mail. EventLink has no results import; Commander events are filed as "Player List Only" (research: `docs/superpowers/notes/2026-11-05-m10-export-research.md`). Overview tab shows the Export card

### Public API (stream kit feeds)

- **Namespace** `Api::V1` (`app/controllers/api/v1/`): `BaseController` has no auth/CSRF, `expires_in 30.seconds, public: true`, ETag/Last-Modified from `Feeds.last_change` (includes participants' users, so renames invalidate), `rate_limit` 120/min per IP → 429 `{"error":"rate_limited"}`; draft/canceled events and unknown slugs return 404 `{"error":"not_found"}`
- **Serializers** `Feeds::Standings`, `Feeds::Rounds`, `Feeds::Info` (`app/serializers/feeds/`, POROs with `call(event, updated:)`) plus `Feeds` helpers; keys mirror the TopDeck relay the OBS kit reads: `updated` epoch seconds (all three), per round `start`/`end` epoch seconds (nil until started/closed) and `clock` seconds, per table `ended` epoch seconds (completed only); standings `id` = `player_id` (UUID, never `player.key`); no decklists, cut rounds named "Top N", `seats` is an object (the kit ignores it), `latest`/`roundTime`/`timerEnd` kept; standings `movement` = places moved up between the two latest closed rounds (null before round 2)
- **Stream kits**: the generic "cEDH PT" kit (`~/Desktop/cEDH PT/Content/Stream Kit/cEDH PT/src`, Podcast tab) accepts a Grindin event link (`https://<host>/t/<slug>`) and reads `standings`/`rounds`/`info` straight from this API (`pod.js`, `control.html`; done 2026-11-04). The P9Q kit (`P9Q 2026/src/kit.js`) is untouched by decision of the owner; if it is ever adapted: `const API` + fetch path (`<base>/api/v1/events/<slug>/<feed>`), `standingsTid` must accept `/t/<slug>`, the `commanders` feed (`crew.php`) has no equivalent (use the feed's `commander` or set autoCmd off), and the "Live from TopDeck" label
- CORS `*` for `/api/v1/*` only (`config/initializers/cors.rb`, rack-cors)

### Background Jobs

Uses Solid Queue for job processing:
- **Tournaments**: `StartSwissRoundJob`, `StartSingleEliminationRoundJob`, `FinishTournamentJob`, `CreatePodsJob`, `CreateSingleEliminationPodsJob`, `FinishRoundJob`
- **Leagues**: `StartPlayRoundJob`, `StartFinalsRoundJob`, `FinishLeagueJob`, `CreatePickupPodJob`; open tables: `ExpireTablesJob` (every minute), `FlagStaleTablesJob` (daily), `CreateCutPodsJob`
- **Events**: `GeocodeJob`, `SubmitResultJob`
- **Results**: `Results::ExpirePendingJob` (recurring, every minute): pending results unconfirmed after `confirmation_timeout_minutes` go to staff review, never auto-accepted
- **Circuits**: `UpdateStandingsJob`
- **Rankings**: `Rankings::RebuildJob` (nightly 05:00; debounced 5 min after an event finishes, a result is corrected on a closed round or a tier changes)
- **Live** (Turbo Streams): `Live::BroadcastTableJob` (a participant's table), `Live::BroadcastPodJob`, `Live::BroadcastRoundJob` (organizer round page via state partial + morph refresh). `refresh_pairings` morph-refreshes the public pairings page (all rounds, any pod change); `refresh_standings` morph-refreshes the public standings page (round published/closed, or a pod change on a closed round)
- Tournaments record `final_position` at finish (used by circuit points)
- **Standings snapshots**: `Round#round_finished` writes `Standings::Snapshot` (each participant's rank, `Feeds::Standings.ranked` order, keyed by round number) before advancing; swiss rounds only (no cut rounds, no leagues); a result corrected on a closed swiss round re-writes the snapshot of the latest closed swiss round only (earlier rounds stay historical); undoing a round discards the reopened round's snapshot and later ones. `EventParticipant#movement_since_last_round` (one query per standings load) feeds the ▲n/▼n/– arrows (`shared/_movement`) and the feed
- **Registration & check-in** (M16, Settings group "Registration & check-in"): `events.decklist_required` (default off: the decklist is optional at registration and in the "You" card of `/t/:slug`, editable until the swiss starts (`Event#points_locked?`), then locked for players; staff still edit it from the roster), `self_check_in_enabled` (default on) + `check_in_opens_hours_before` (default 3) → `Event#check_in_opens_at` / `#check_in_open?`; `PATCH /tournaments/:id/event_participants/check_in` (signed-in enrolled player, not waitlisted, window open, before the swiss) stamps `checked_in_at`; the "You" card shows the Check in button in the window and "Check-in opens at …" before it. The roster check-in is unchanged. The "You" card colours its chips: "You are registered" green (`data-you-state`), decklist "Missing" orange (`data-decklist-missing`); leaving is a red **Drop** (`.you-drop`, before the swiss) that opens a `<dialog>` (Stimulus `dialog`) with "Keep my place" and the real Drop button (`data-drop-confirm`)
- **Date to be announced** (2026-11-27, tournaments): `events.date_tba` (checkbox under the dates in the tournament form, in `Tournament::SETTINGS_ATTRIBUTES`). The dates stay required (the organizer's estimate orders the lists and sets the season); while set, every public date reads `play.events.date_tba` (`event_date(event, format)` in `EventsHelper`; tickets show "TBA"), `Feeds::Info` returns nil `starts_at`/`ends_at`, and `Event#check_in_opens_at` is nil (no self check-in). Organizer pages still show the date
- **Live preview** (New tournament + Settings, `xl` and up): `app/views/organizer/tournaments/{new,edit}.html.erb` wrap the form card and an `<iframe>` in `live_preview_controller.js`, which rebuilds the iframe URL from the form's fields 400 ms after each change. `Organizer::PreviewsController` (`GET /organizer/tournaments/preview`, `GET /organizer/tournaments/:id/preview`) assigns the values to an unsaved record (placeholder slug/id) and renders `play/events/show` in the play layout; the cover (a file) and the state are not previewed; CSP `frame-ancestors 'self'`. The permitted settings live in `Tournament::SETTINGS_ATTRIBUTES` (shared with `Organizer::TournamentsController`), `Tournament.format_for_game` maps the Format select to `format`
- **Standings display options** (M14, tournaments only, Settings group "Standings"): `events.show_beaten_in_standings` / `show_unique_in_standings` (default off) add the Beaten / Unique columns, tooltips and help lines to the public standings (`/t/:slug/standings` and the modal); `hide_standings_until_finished` (default off) → `Event#standings_hidden?` (set and not finished): the public page and modal show the card "Standings are published when the tournament ends" instead of the table (Standings tab kept) and `Feeds::Standings` returns `standings: []`. Organizer mode (roster, desk rows) always shows everything; the tiebreaker order is unchanged

### Deployment

- **Kamal 2** (`config/deploy.yml`, `.kamal/secrets`) to a single VPS: image `ghcr.io/kakahpt/grindin-station`, kamal-proxy with Let's Encrypt, Postgres/PostGIS accessory on `127.0.0.1` (`config/postgres/init.sql` creates the `grindin_app` role, not a superuser, and the 4 databases it owns, plus the extensions; the app connects as `grindin_app`, the `grindin` superuser is for the accessory and backups), Active Storage on `/rails/storage` (`production_local`), Solid Queue inside Puma. Host/domain from `GS_VPS_HOST`/`GS_DOMAIN`; health check `/up`
- **Workflows**: `.github/workflows/ci.yml` (tests, lint, simulation, and a `docker` job that builds the image); `.github/workflows/deploy-staging.yml` deploys the **test site** after green CI on `main`; `.github/workflows/deploy.yml` deploys the **real site** on a push to the `production` branch (or Run workflow on that branch: `setup`/`deploy`), and refuses a commit that is not on `main` or whose five checks did not pass (`bin/production-gate`)
- **Test site (2026-12-01)** `https://staging.grindin.cedhpt.com`: `config/deploy.staging.yml` (service `grindin-station-staging`, same image and VPS, `secrets_path: .kamal/secrets.staging`, own volume, 768 MB cap, no accessories), role `grindin_staging` owning four `grindin_station_staging*` databases on the real site's Postgres (`config/postgres/staging.sql`, run once by hand). `GS_STAGING=1` (`lib/staging.rb`, loaded by `config/initializers/staging.rb`, not autoloaded): `Staging::Gate` puts HTTP Basic (user `grindin`, `STAGING_PASSWORD`, 12+ characters or the app refuses to boot) in front of every address but `/up`; the right password leaves a 30-day `staging_pass` cookie (HMAC of the password, voided by a new one) so phones are not asked on every visit, robots.txt disallows all, every response `X-Robots-Tag: noindex, nofollow`; `Features` reads the `staging` set (everything on); the TEST SITE strip (`shared/_staging_strip`, not in the full-screen `screen`/`timer` layouts); a sign-up is confirmed and signed in at once (no mail on staging); `db/seeds.rb` does nothing on staging (it starts empty; `db:prepare` would otherwise seed a fresh database); `deploy_timeout: 90` for the first boot. No SMTP, OAuth, JARVIS or master key (own `SECRET_KEY_BASE`). Flow: merge → staging → the owner tests → the `production` branch moves forward on the owner's word (a ruleset lets only a repository admin push it; the `production` environment accepts only that branch). Spec `docs/superpowers/specs/2026-12-01-staging-site-design.md`
- Secrets: `RAILS_MASTER_KEY`, `POSTGRES_PASSWORD` (superuser) and `POSTGRES_APP_PASSWORD` (app role), hex only, `SSH_PRIVATE_KEY`, optional `SSH_KNOWN_HOSTS`, OAuth and SMTP; see `docs/superpowers/notes/2026-11-04-m4-vps-checklist.md`
- Not yet verified without a VPS/Docker: image build, Let's Encrypt, `init.sql`, workflow, cron, restore

### Database

- **PostgreSQL** with PostGIS for location data (activerecord-postgis-adapter)
- **UUID primary keys** across all models (pgcrypto `gen_random_uuid()`)
- **Solid Cache**, **Solid Queue**, and **Solid Cable** for Rails infrastructure
- **Kaminari** for pagination
- **pgcrypto** extension enabled (for `gen_random_uuid()`)

### Testing

- Minitest with system tests using Capybara/Selenium (headless Chrome); `use_phone_viewport` emulates a 390 px phone over CDP (headless Chrome will not shrink a window below 500 px)
- SimpleCov for coverage reporting with parallel worker support
- WebMock for HTTP stubbing in tests
- Fixtures in `test/fixtures/` with sample tournament data
- Service tests in `test/services/`
- Tournament-day flows (self-report/confirm/contest, judge calls, round close/cut/undo, roster, printing) have controller tests plus system tests
- Performance: `bin/rails "grindin:lighthouse[url]"` (mobile Lighthouse, fails below 90); scores in `docs/superpowers/notes/2026-11-04-m3-lighthouse.md` and `2026-11-04-m7-lighthouse.md`
- Run with parallel workers: `bin/rails test` (uses `:number_of_processors` workers)

## Code Conventions

- Ruby style follows Rails Omakase via rubocop-rails-omakase
- Frozen string literals enforced (`# frozen_string_literal: true`)
- Strong parameters validation using `params.expect` (Rails 8 permit API)
- Service objects in `app/services/` with module namespaces
- Concern-based organization for shared behavior
- ActiveJob for background processing
- STI for Event types (Tournament, League) and Result types (Win, Draw, Loss, Eliminated, Advance, Penalty)
- Double-quoted strings (Style/StringLiterals)
- Explicit block forwarding (Naming/BlockForwarding: explicit)
- Hash syntax shorthand disabled (Style/HashSyntax: never)
- **Merging:** the repository has no branch protection (private, free plan). Merge a PR only after `gh pr checks <n>` shows all five checks passing (lint, scan_ruby, scan_js, test, docker); `bin/brakeman --no-pager` locally before opening a PR.

## Rubocop Config Highlights

- Plugins: `rubocop-rails`, `rubocop-performance`, `rubocop-capybara`
- `Style/CollectionMethods`: prefer `map` over `collect`, `find` over `detect`, `reduce` over `inject`, `select` over `find_all`
- `Style/HashSyntax`: `EnforcedShorthandSyntax: never` (use `key: value` not `{key}`)
- `Style/NumericLiterals`: `MinDigits: 15` (underscore separators for large numbers)

## Routes Structure

```
GET  /                           → pages#home (landing: fair seats, waiting list, Featured tournaments, upcoming tournaments)
POST /waitlist                   → waitlist_signups#create (organiser waiting list, 5 per 10 min per IP)
GET  /privacy                    → pages#privacy (privacy notice, `privacy.*` in en/pt/es; linked from the application/public/play footers, the sign-up form and the waiting list; keep it true to the code when the stored data changes)
POST /locale                     → locales#update (EN/PT/ES switch: locale cookie, back to the page)
POST /registrations              → registrations#create
GET/POST /session                → sessions (create/destroy)
POST /passwords/:token           → passwords (reset)
GET  /tournaments                → tournaments#index (tickets, ?filter=past; show redirects to /t/:slug, rounds/:id to /t/:slug/pairings?round=N)
GET  /leagues                    → leagues#index/show (tickets; league page with the event header)
GET  /circuits                   → circuits#index/show (organizer circuits: cards, standings table, event tickets; linked from /rankings)
GET  /events                     → events#index (tickets, ?filter=past; filters q/season/country/organizer/play (`Event::PLAYS` via `Event.with_play`), chips, Featured strip, ?view=grid|list remembered in cookie `events_view`)
GET  /rankings                   → rankings#show (tab=points|elo|teams + filters, see Rankings)
GET  /auth/:provider/callback    → omniauth_callbacks#create (+ /auth/failure)
GET/PATCH/DELETE /account        → accounts (DELETE /account/identities/:id unlinks)
GET  /p/:handle                  → profiles#show (public profile, history)
GET  /notifications              → notifications#index
GET  /up                         → rails/health#show (health check)
GET  /robots.txt, /sitemap.xml   → robots#show (private areas disallowed, points at the sitemap), sitemaps#show (public pages of modules that are on, visible tournaments/leagues, circuits, organizers, public profiles; 1 h cache); staging answers Disallow-all in Staging::Gate
GET  /admin, /admin/audit, /admin/errors(/:fingerprint), POST /admin/errors/:fingerprint/resolve, /admin/events, PATCH /admin/events/:id/{featured,tier}, /admin/invitational(/export.csv), /admin/organizers + PATCH /admin/organizers/:id/{approve,decline,revoke} → admin/* (site admins only, 404 otherwise)
GET  /api/v1/events/:slug/{standings,rounds,info} → api/v1/events (public JSON, 30 s cache, CORS)

Play namespace (/t/:slug, public; draft/canceled events 404 for non-staff):
GET  /t/:slug                    → event page (counts; own entry, decklist, drop)
GET  /t/:slug/pairings           → pairings (?round=N)
GET  /t/:slug/standings          → standings (Win %)
GET  /t/:slug/timer, /t/:slug/me → round timer, player's table

Organizer namespace (requires organizer auth):
GET/POST /organizer              → organizer/tournaments#index (root)
REST /organizer/tournaments      → CRUD + event_participants, infractions, rounds/pods/results/infractions/seatings
POST /organizer/leagues/:id/create_pickup_pod
REST /organizer/leagues          → CRUD + same nested resources
REST /organizer/circuits         → CRUD + nested tournaments (new/create)
```

## Key Files to Understand

- `app/models/event.rb`: Base class for Tournament/League, handles shared event logic
- `app/models/tournament.rb`: Swiss + single-elimination tournament logic
- `app/models/league.rb`: League/pickup play with wagers
- `app/models/event_participant.rb`: Player registration, scoring, rank calculations
- `app/models/infraction.rb`: MTG-style infraction system
- `app/models/result.rb`: STI for match outcomes
- `app/models/circuit.rb`: Multi-event standings container
- `config/routes.rb`: Nested resource structure with organizer namespace
- `app/services/tournaments/strategies/swiss_matcher.rb`: Swiss pairing with swaps
- `app/services/tournaments/strategies/spread_matcher.rb`: Serpentine spread matching
- `app/services/tournaments/uneven_pod_generator.rb`: pod sizes (4s, then 3s or byes)
- `app/services/scoring/point_wager.rb`: League score/wager calculations
- `app/services/circuits/rebuild_standings.rb`: Circuit standings from the points rules
- `app/models/play/table_state.rb`: state of a player's table (page and Turbo broadcasts)
- `app/queries/profiles/history.rb`: public profile history (position, W-L-D, seats, decklist rules)
- `app/services/accounts/`: `ConnectIdentity` (OmniAuth), `Anonymize` (account deletion)
- `app/jobs/live/`: Turbo Stream broadcast jobs
- `app/controllers/concerns/authentication.rb`: Auth implementation
- `app/controllers/application_controller.rb`: Base controller with Prosopite N+1 detection
