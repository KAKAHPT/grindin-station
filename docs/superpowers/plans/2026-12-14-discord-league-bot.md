# Discord league bot Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Grindin bot in a league's Discord channel: register, tables, pod closed with a Convoke link, results, judge, top 16, staff commands, automatic posts; set up from Organizer mode.

**Architecture:** Discord HTTP interactions handled by the Rails app (`POST /discord/interactions`, Ed25519-verified), each command mapped to the league services the site already uses; the bot writes through Discord's REST API from jobs (`Discord::Client`); one Discord message per table, edited after every change; Convoke's partner API makes the online table.

**Tech Stack:** Rails 8, OpenSSL Ed25519, Net::HTTP, Solid Queue jobs, WebMock in tests, Stimulus for the Discord tab selects.

**Spec:** `docs/superpowers/specs/2026-12-14-discord-league-bot-design.md`

## Global Constraints

- Module `discord` (`config/features.yml`: shared false, test true, staging true); every route inside `constraints(Features.constraint(:discord))`.
- Secrets only from ENV: `DISCORD_BOT_TOKEN`, `DISCORD_APPLICATION_ID`, `DISCORD_PUBLIC_KEY`, `CONVOKE_API_KEY` (added to `config/deploy.yml`, `.kamal/secrets`, the deploy workflows like `JARVIS_API_TOKEN`). Never logged, never in a message.
- Standings in Discord: always the top 16 + the asker's place.
- Results through the same service as the site; only the winner reports a win; first valid report wins.
- One Discord message per table; no threads.
- i18n parity en/pt/es for every text (site and bot, keys under `discord.*`).
- Monochrome + gold #e9d58c on the site; the bot's embeds use gold `0xE9D58C` as their colour bar.
- TDD; rubocop `--force-exclusion`, brakeman, herb before each push.

## Review Focus

1. Two presses of Join for the last seat at once → one pod, the other gets "Table is full" (row lock already in `Join`); test with two threads.
2. Two I won presses (two players) at once → one result; the second sees "This table already has a result".
3. An interaction from a channel of the same server that is not the league's → private "use #channel", nothing changes.
4. A player whose Discord link was removed (Unlink) mid-league → `/won` answers the link message; the table is untouched.
5. Discord down or 429 while syncing a table message → the job retries; the site never waits on Discord.

---

### Task 1: Module, settings and registration mode

**Files:** `config/features.yml`, `app/models/features.rb` (name list), migration `add_registration_mode_to_events`, `app/models/league.rb`, league settings form (`organizer/leagues/_form`), public league page register box (`leagues/_registration` or where Register is drawn), `LeagueRegistrationsController#create`, locales.
**Produces:** `League#registration_mode` (`"site" | "discord" | "invite"`), `League#registers_on_site?`.
- [ ] Test: with `registration_mode: "discord"` the league page shows `[data-register-discord]` and no Register button; `POST` registration refused (`registration_closed_here`). `invite`: no Register, invitations accepted.
- [ ] Migration (string, default "site", null false, check constraint), model enum-like validation, form select (leagues only), page box, controller guard.
- [ ] Green, commit.

### Task 2: Discord app config, signature check, interactions endpoint

**Files:** `app/lib/discord/config.rb` (or `lib/discord.rb` loaded like `lib/staging.rb`), `app/controllers/discord/interactions_controller.rb`, `app/services/discord/signature.rb`, routes, `config/deploy.yml`, `.kamal/secrets`, workflows.
**Produces:** `Discord.configured?`, `Discord::Signature.valid?(body:, timestamp:, signature:)`, `POST /discord/interactions` answering PING `{type: 1}`.
- [ ] Tests with a generated Ed25519 key pair (`OpenSSL::PKey.generate_key("ED25519")`): good signature PING → 200 `{"type":1}`; bad/missing → 401; timestamp older than 5 min → 401; unconfigured → 404; module off → 404.
- [ ] Implement (`OpenSSL::PKey.new_raw_public_key("ED25519", [hex].pack("H*")).verify(nil, sig, ts + body)`), no CSRF, no session, `rate_limit` 300/min per IP.
- [ ] Green, commit.

### Task 3: Command registration

**Files:** `app/services/discord/commands.rb` (the command list), `lib/tasks/discord.rake` (`discord:commands`), `app/services/discord/client.rb`.
**Produces:** `Discord::Client#put_commands(list)`, `#post_message(channel_id, payload)`, `#edit_message(channel_id, message_id, payload)`, `#guild_roles(guild_id)`, `#guild_channels(guild_id)`, `#edit_interaction(token, payload)`; `Discord::Commands::LIST` (register, leave, deck, open, start3, won, draw, correction, judge, me, standings, tables, link; staff: cancel, fix, drop, add, close, cut) with en/pt/es names and descriptions (`name_localizations`).
- [ ] Tests (WebMock): the PUT body lists every command with localizations; 429 → `Discord::RateLimited(retry_after)`; 5xx → `Discord::Unavailable`; the token only in the Authorization header.
- [ ] Implement, deploy step runs `bin/rails discord:commands` after migrate (in the deploy workflows, skipped without the token).
- [ ] Green, commit.

### Task 4: Account link card

**Files:** `app/views/accounts/show.html.erb` (Linked accounts), locales, `test/controllers/accounts_discord_link_test.rb`.
- [ ] Test: with the module on and Discord configured, `/account` has its own card `section[data-account-discord]`: not linked → "Not connected" and `[data-link-discord]` Connect Discord (POST `/auth/discord`); linked → `[data-discord-linked]` "Connected: <name>" and `[data-discord-disconnect]` (DELETE the identity); linked as the only sign-in → no Disconnect, the set-a-password line; the Linked accounts card never lists Discord then (Google still there).
- [ ] Implement on the existing OAuth link (no new flow). Green, commit.

### Task 5: League ↔ server link and the Discord tab

**Files:** migration `create_league_discord_links`, `app/models/league_discord_link.rb`, `app/controllers/organizer/league_discord_controller.rb` (show, connect, callback, update, destroy), `app/views/organizer/leagues/_discord.html.erb`, `LeaguesHelper#organizer_league_tabs` (tab `discord`, organizer only, module on), `AuditEvent::ACTIONS`, locales.
**Produces:** `LeagueDiscordLink` (columns per spec), `League#discord_link`, `Discord::InstallState.sign(league:, user:)` / `.verify(token)` (MessageVerifier, purpose `discord_install`, 10 minutes).
- [ ] Tests: connect redirects to `https://discord.com/oauth2/authorize?...scope=bot+applications.commands...&state=`; callback with a bad/old state → refused; good → link saved, audited `league_discord_connected`, lands on the tab; update keeps only ids that are in the server's lists (stubbed); player roles are a multiple choice (`player_role_ids[]`), none chosen → refused `player_roles_blank`; channel taken by another league → refused; destroy → `disconnected_at`, audited; judge/scorekeeper → 404 on every action.
- [ ] Implement; the tab reads roles/channels through the client (cached 5 min), the language, standings post, Convoke switch, invite link for the public page.
- [ ] Green, commit.

### Task 6: Who is who, and player registration commands

**Files:** `app/services/discord/interaction.rb` (parsed, signed payload), `app/services/discord/context.rb` (league, user, participant, roles; refusals), `app/services/discord/commands/register.rb`, `leave.rb`, `deck.rb`, `app/services/discord/reply.rb` (ephemeral texts and embeds).
**Produces:** `Discord::Context.for(interaction)` → `context.league`, `.user`, `.participant`, `.player?`, `.staff?`; refusals `:no_league | :wrong_channel | :not_linked | :no_role | :not_staff`.
- [ ] Tests through the endpoint for each refusal (private reply text) and the happy path: `/register` creates the entry as the site does (waiting list respected), `/leave`, `/deck` saves the decklist.
- [ ] Implement. Green, commit.

### Task 7: The table message

**Files:** migration `add_discord_and_game_link_to_league_tables`, `app/services/discord/table_message.rb` (payload for each state), `app/jobs/discord/sync_table_job.rb`, `app/services/discord/commands/open.rb`, `start3.rb`, `tables.rb`, button handler `join` / `leave` (custom_id `t:<table_id>:join`), `LeagueTable` after_commit hook (module on and league linked).
**Produces:** `Discord::TableMessage.for(table, locale:)` → Discord message JSON; states open/filling/closed/finished/expired/canceled.
- [ ] Tests: payloads (1/4 with Join · Leave; pod closed with seats 1–4 as `<@id>` mentions and I won · Draw; finished "X won · +N points"; no e-mail anywhere); sync posts once then edits by `discord_message_id`; a table changed on the site also syncs; Join by someone without any of the player roles refused privately (and accepted with the second of two roles); concurrent last-seat joins → one pod.
- [ ] Implement. Green, commit.

### Task 8: Results from Discord

**Files:** `app/services/leagues/tables/report.rb` (extracted from `LeagueTablesController#report`: report, notify the others, broadcast), controller uses it, `app/services/discord/commands/won.rb`, `draw.rb`, `correction.rb`, buttons `won` (→ private confirm `won_yes` / `won_no`), `draw`, `confirm`.
- [ ] Tests: the site's league report tests stay green; I won by a seated player → private confirm → Yes → game closed, message finished; not seated → "You are not at this table"; second report → "already has a result"; league with `result_confirmation` → message shows Confirm for the other three; `/correction` → staff request as the site.
- [ ] Implement. Green, commit.

### Task 9: Convoke link

**Files:** `app/services/convoke/client.rb` (`create_game(table)` → `{url:, password:}`), `app/jobs/convoke/create_game_job.rb` (after Fill when the link's `convoke` is on and `CONVOKE_API_KEY` set), `/link <url>` command (https only, max 300 chars), site: league table card and My round show "Play online" when `game_url`.
- [ ] Tests (WebMock on `https://api.convoke.games/api/game/create-game`, header `x-api-key`): payload private, format commander, bracketLevel CEDH, seatLimit = seats, discordPlayers ids and names in seat order, no e-mail; success → message edited with the link button; failure/timeout → "No automatic link · use /link"; `/link` by a seated player only.
- [ ] Implement. Green, commit.

### Task 9b: Pictures drawn by Grindin (result, /me)

**Files:** `app/services/discord/pictures/result.rb`, `app/services/discord/pictures/player.rb` (SVG from ERB templates in `app/views/discord/pictures/`), `app/services/discord/pictures/render.rb` (`Vips::Image.new_from_buffer(svg, "")` → PNG), `Dockerfile` (copy Sora + Manrope `.ttf` into `/usr/local/share/fonts`, `fc-cache`), `app/services/commanders/art_file.rb` (cached art crop bytes, 5 s timeout).
**Produces:** `Discord::Pictures::Result.png(pod)` and `Discord::Pictures::Player.png(participant)` → PNG bytes, 1040 px wide.
- [ ] Tests: PNG signature and width 1040; the SVG holds the winner's name, "+points", new place, the four names and changes, never an e-mail; no registered commander → league cover, else plain background; art fetch failing → plain background, no error; `/me` picture holds place, points, record, win rate, games, distance to 16th.
- [ ] Implement; the table message's finished state (Task 7) attaches the result picture and keeps the four mentions in its text.
- [ ] Green, commit.

### Task 10: Info and judge commands

**Files:** `app/services/discord/commands/me.rb` (deferred answer, then the Task 9b picture), `standings.rb` (top 16 + own place as the owner's option B: an ANSI code block, places 1–3 gold, scores cyan, records grey, moves green/red, own line green; same query as the site), `judge.rb` (`JudgeCalls::Open`, owner's option A: plain text mentioning the staff role and the four, Open Judge Center).
- [ ] Tests: `/standings` lists exactly 16 rows when 20 players + the asker's place line when 18th; `/me` numbers equal the league page's; `/judge` with the Judge Center off → private "Judges are not on in this league".
- [ ] Implement. Green, commit.

### Task 11: Staff commands

**Files:** `app/services/discord/commands/staff/*.rb` (cancel, fix, drop, add, close, cut) calling `Leagues::Tables::DecideCancel`/`ResolveCorrection`, `Leagues::Leave`, `Registrations::Enroll`, `Leagues::Lifecycle`.
- [ ] Tests: each refused without the staff role or without being the league's staff on Grindin; each audited with the staff member as actor; `/add @player` without a linked account → private "That player has not linked Discord".
- [ ] Implement. Green, commit.

### Task 12: Automatic posts

**Files:** `app/jobs/discord/post_standings_job.rb` (after a game when `after_game`; daily 12:00 league time zone via `config/recurring.yml` when `daily`), expiring-table warning (from `Leagues::ExpireTablesJob`, 15 minutes before), stale table (from `FlagStaleTablesJob`), lifecycle posts (start, close, cut with the cut tables) from `Leagues::Lifecycle`.
- [ ] Tests: one standings post per finished game (top 16), none when `off`; daily job posts once per linked league; the lifecycle posts fire once.
- [ ] Implement. Green, commit.

### Task 13: Docs, full suite, staging

- [ ] CLAUDE.md section "Discord league bot"; spec link.
- [ ] Full `bin/rails test` and `bin/rails test:system`; rubocop, brakeman, herb.
- [ ] PR, five checks, merge, staging deploy; the owner sets the Discord app and keys (spec "Outside the code"), then `discord:commands` on staging and a test server.
