# Discord league bot: design

Owner's request and decisions, 2026-12-14 (chat). Status: design approved in chat; visuals to be shown before any code.

## Why

Leagues live inside a Discord server: the players meet in a channel, open pods there and play online. Today a
league on Grindin is run from the site only, so the players go back and forth between Discord and the site. The
owner wants a Grindin bot in the league's Discord channel that registers players, opens tables, closes pods,
gives the online table link and takes the result, with the league's rules and data staying on Grindin.

Some leagues are closed: only the players the server gives a role to may join. Then the site shows no Register
button; the players register from Discord with `/register`, and the bot checks the role.

## Goals

- Any organizer can add the Grindin bot to their own server from Organizer mode and set it up on Grindin.
- A player links their Discord account on `/account` once; from then on the bot knows who they are.
- In the league's channel: register, open and join tables, see the pod closed with its seat order and a
  Convoke link, report the result, ask for a correction, call a judge, see their place and the top 16.
- One message per table, edited as the table changes (open 1/4 … pod closed … result). No message per event.
- Staff commands for the server's staff role.
- Automatic posts: the top 16, warnings for tables about to expire or stale, league start, close and cut.

## Non-goals

- Tournaments (Swiss events) on Discord. Leagues only.
- SpellTable (no public API). Convoke only, plus a pasted link (`/link`).
- A bot process connected to Discord all day (gateway). The bot answers Discord's HTTP interactions only.
- Players without a Grindin account (owner chose option A: link the account first).
- Confirmation by the others when the league does not ask for it (owner: the result works as on the site).

## Anti-goals (a failure even if it works)

- Anyone outside the four players closing a table, or a player reporting someone else's win.
- A command acting on another league, server or channel than the one set up.
- The bot token, the Convoke key or a player's e-mail appearing in a message, a log or the chat.
- The channel flooded: one message per table, the top 16 at most after each game or once a day.

## Decisions (owner)

1. **Standings are always the top 16** (`/standings` and the automatic post), plus the asker's own place.
2. **Results as on the site.** The winner reports ("I won", only for themselves); any of the four reports a draw;
   the first valid report counts; a league with `result_confirmation` asks another player of the table to
   confirm, exactly as on the site. Mistakes: `/correction`, decided by the staff.
3. **A private "Confirm you won? Yes · No"** after I won (only the presser sees it), against a slip of the finger.
4. **Only the four at the table** can press I won / Draw; anyone else gets a private "You are not at this table".
5. **One message per table**: opened (1/4 with Join · Leave), filling (2/4, 3/4), pod closed (the seat order with
   the four mentioned, the Convoke link under it, I won · Draw), finished ("Rui won · +120 points"). No thread.
   A player sits at one table at a time, so a command in the channel knows its table.
6. **Convoke link made automatically** when the pod closes; the players' Discord ids and names go to Convoke
   behind the scenes, never shown with the link. If Convoke fails or is off: "No automatic link", and `/link`.
7. **Account link only on `/account`** (Linked accounts card, Discord; owner, 2026-12-14: never on the league page).
   The player links their Discord user there once and it is linked for every league. `/register` without a link
   answers privately with a link to `/account`, and nothing else.
8. **Setup on Grindin, not in Discord**: Organizer mode → league → Discord tab → Add to Discord (Discord's own
   screen, only someone who manages that server can add a bot) → back on Grindin, pick the player roles (one or more), the
   staff role and the channel from lists read from the server. One league per channel; a server may hold several.
9. **Registration mode** of a league: `site` (Register on the league page, as today), `discord` (no Register on the
   site; `/register` with one of the player roles) or `invite` (no Register; the organizer's invitations, as tournaments).
10. **Discord application made like JARVIS's**: an application in Discord's developer portal, the bot token kept as a
    deploy secret, never in the chat. This one is a new public application "Grindin Station" (JARVIS's bot is the
    owner's private one). The owner creates it when the work reaches that step; I give the exact clicks.
11. **Look of each message (owner's picks, 2026-12-14, from `public/zz-discord-bot-v2.html`)**:
    - Top 16 (`/standings` and the channel post): **B**, a coloured code table (ANSI): places 1–3 gold, scores
      cyan, records grey, moves ▲ green / ▼ red, the asker's line green under a rule. Discord on phones shows it
      without colours (accepted).
    - Game result: **C**, a picture drawn by Grindin (PNG): the winner's commander art with "VICTORY", the name,
      points won, score and new place, the four players with their changes, the league's name, the Grindin mark;
      the message text mentions the four (a picture cannot).
    - `/me`: **C**, a picture drawn by Grindin: place, points, record, win rate, games, the score line over the
      league, the distance to the 16th place, the cut.
    - Judge call: **A**, plain text mentioning the staff role and the four, with Open Judge Center.
    - Pod closed and the table message: as first shown (approved). `/register` answers: as first shown (A).
    - The winner's commander is the one the player registered in this league (Commander / Partner or their
      Moxfield deck), never read from Convoke (Convoke tells us nothing back); its art is `CommanderArt`
      (Scryfall art crop). No commander registered → the league's cover, else a plain Grindin background.

## How it works

### Discord side

- One Discord application "Grindin Station" serves both Sign in with Discord (already in the site:
  `DISCORD_CLIENT_ID/SECRET`, `identities` with `provider: "discord"`, `uid` = the Discord user id) and the bot
  (`DISCORD_BOT_TOKEN`, `DISCORD_APPLICATION_ID`, `DISCORD_PUBLIC_KEY`; deploy secrets like `JARVIS_API_TOKEN`).
- Discord sends every slash command and button press to `POST /discord/interactions`. The app checks Discord's
  Ed25519 signature over timestamp + body with `DISCORD_PUBLIC_KEY` (OpenSSL), refuses anything else with 401,
  and answers within Discord's 3 seconds. Slow work (Convoke, posting) answers "deferred" and finishes in a job
  that edits the reply through the interaction's webhook.
- The commands are registered once per deploy by `bin/rails discord:commands` (global commands), never by hand.
- The bot writes through Discord's REST API with its token: post and edit the table message, the automatic posts.
  `Discord::Client` is the only class that talks to Discord; a 429 waits `retry_after` once inside the job and
  otherwise retries the job; errors never carry Discord's own text to the players.
- Permissions asked at install: View Channel, Send Messages, Embed Links, Read Message History, Mention roles
  (only `/judge` mentions a role, the staff role; players are mentioned as users).

### Who is who

- Each interaction carries `guild_id`, `channel_id`, `member.user.id`, `member.roles` and `locale`, signed by
  Discord. The league is `LeagueDiscordLink.find_by(guild_id:, channel_id:)`; anything else answers privately
  "This channel has no Grindin league" (or the league's channel name when the server has one).
- The person is `Identity.find_by(provider: "discord", uid: member.user.id)&.user`; none → the link message.
- Player commands need any one of the league's player roles (owner, 2026-12-14: a league may allow several roles; the
  setting is a multiple choice, at least one); staff commands the staff role and a linked account that is
  staff of the league (`event_staff`) or its owner. Roles are read from the signed payload only.
- Replies to one person are ephemeral (only they see them). The bot's language follows the interaction's
  `locale` when it is en, pt or es, else English; the channel's messages use the language picked on the Discord tab (`language`, default en).

### Data (new)

- `league_discord_links`: league (unique), `guild_id`, `guild_name`, `channel_id` (unique with guild),
  `channel_name`, `player_role_ids` (string array, at least one, each a role of that server), `staff_role_id`, `standings_post` (`after_game | daily | off`, default
  `after_game`), `convoke` (boolean, default true), `language` (en|pt|es), `connected_by` (user),
  `connected_at`, `disconnected_at`. Audited `league_discord_connected | league_discord_changed |
  league_discord_disconnected`.
- `events.registration_mode` (`site | discord | invite`, default `site`; leagues only; in the league settings).
- `league_tables`: `discord_message_id`, `discord_channel_id` (where its message lives), `game_url`,
  `game_password`, `game_link_source` (`convoke | pasted`).
- No Discord data on `users`: the link is the existing `identities` row.

### Flows

- **Install**: `GET /organizer/leagues/:id/discord/connect` (league organizer only) redirects to Discord's
  authorize page (scope `bot applications.commands`, the permissions above, `state` = a signed, 10-minute token
  of league + user). Discord returns to `GET /organizer/discord/callback?guild_id=&state=`; the state is checked,
  the link saved (roles and channels not yet picked), and the organizer lands on the Discord tab to pick them
  from `GET /guilds/:id/roles` and `/channels` (text channels the bot can post in). Disconnect removes the link
  (the bot stays in the server until the server removes it; the tab says so).
- **Register**: `/register [deck]` → checks → `Registrations` as on the site (`League#accepts_registrations?`, one
  entry per player, the waiting list rules); private answer. `/leave` → `Leagues::Leave`. `/deck <link>` →
  the same decklist save as the league page.
- **Tables**: `/lfg` (owner, 2026-12-14: players say LFG, not open) → `Leagues::Tables::Open`; the bot posts the table message. Join / Leave buttons →
  `Join` / `Leave`; `/start3` → `StartWithThree`. Any change to a table, from Discord or from the site, edits
  its message (`LeagueTable` after commit → `Discord::SyncTableJob`). Tables opened on the site are posted in
  the channel too, so the channel always mirrors the league.
- **Pod closed** (`Fill`): the message shows the seat order with the four mentioned; `Convoke::CreateGameJob`
  asks Convoke for a private Commander table, bracket cEDH, competitive, 4 (or 3) seats, with the Discord
  players, then edits the message with "Play on Convoke" (link button) and the password if any. The link shows
  on the site's league table and My round too.
- **Result**: I won → private confirm → `Leagues::Tables::Report` (extracted from `LeagueTablesController#report`
  so the site and the bot share it) → the message becomes the result. Draw likewise (no confirm step). With
  `result_confirmation`, the message shows "Waiting for a confirmation" and a Confirm button for the other three.
  `/won`, `/draw`, `/correction <reason>` do the same as the buttons.
- **Judge**: `/judge` → `JudgeCalls::Open` for the player's pod (Judge Center on); the channel gets "Table of
  Rui needs a judge" mentioning the staff role; the call is in the league's Judge Center as today.
- **Info**: `/me` (place, score, W-L-D, games, games still needed for the cut), `/standings` (top 16 + own place),
  `/tables` (waiting tables with Join). All private.
- **Staff**: `/cancel <table>`, `/fix <game>`, `/drop @player`, `/add @player`, `/close`, `/cut`, each through
  the existing service with the staff member as the actor.
- **Automatic posts**: top 16 after each game or once a day at 12:00 (league's time zone) or never; a table
  expiring in 15 minutes; a full table without a result for 7 days (also to the staff, as today); the league
  started, closed, cut made with the cut tables.

### Site side (what people see)

- `/account` → its own **Discord** card (owner, 2026-12-14, like TopDeck's Social links): not connected = "Not
  connected", one line (play leagues on Discord, every league and server) and Connect Discord (the existing Discord
  OmniAuth); connected = "Connected: <Discord username>" large and a Disconnect button in the ways-out dark glass
  (red dot). When Discord is the account's only way to sign in (`can_unlink_identity?` false) there is no Disconnect,
  only the line to set a password first. The Linked accounts card then lists only the other providers (Google), so
  Discord is never shown twice. Connecting confirms under the bell ("Discord connected as …").
- Organizer mode → league → new tab **Discord** (organizer only): not connected (what it does, Add to Discord);
  connected (server, channel, player roles (multiple choice), staff role, language, standings post, Convoke switch, Save,
  Disconnect, last sync state). League settings: Registration (`site | discord | invite`).
- Public league page with `discord` mode: no Register; a box "Registration is on Discord" with "Join the server"
  (the server's invite link, typed by the organizer) and the line "type /register in #channel". No linking there
  (owner): a signed-in player without Discord linked reads one plain line that it is done on their account page.

### Pictures (result, `/me`)

- Drawn on the server as SVG (the site's fonts and colours) and turned into PNG by libvips (already in the image;
  Sora and Manrope font files copied into the image for librsvg), 1040 px wide, attached to the message.
- Made in the job that edits the message, never in the 3-second interaction answer (`/me` answers "deferred",
  then the picture follows). The commander art is fetched once and cached (Scryfall's art crop), never hotlinked
  into the PNG at request time without a timeout; a failed art falls back to the plain background.
- The picture never holds an e-mail or anything private; names are the players' public names.

## Module and switches

- New module `discord` in `config/features.yml` (off on the real site, on in test and staging) and Admin → Modules.
- Without `DISCORD_BOT_TOKEN`/`DISCORD_PUBLIC_KEY` the Discord tab says the bot is not set up on this site and
  the interactions endpoint answers 404.
- Without `CONVOKE_API_KEY` Convoke is skipped (the switch shows "Not available on this site").

## Outside the code (owner)

1. Discord developer portal, as for JARVIS: new application "Grindin Station" (icon = the logo), Bot (public),
   Installation (guild install, scopes `bot applications.commands`), Interactions Endpoint URL =
   `https://<site>/discord/interactions`, OAuth2 redirect = `https://<site>/organizer/discord/callback` and the
   existing `/auth/discord/callback`. Keys into the deploy secrets (never the chat).
2. Convoke: ask for a partner API key (the message drafted for the owner to send in Convoke's Discord).

## Testing

- Signed interaction fixtures (a test key pair; the endpoint refuses bad, missing or old signatures).
- Every command and button through the endpoint: wrong channel, no link, no role, not at the table, already
  reported, confirm step, draw, correction, staff only.
- Discord REST and Convoke stubbed with WebMock; the message bodies checked (top 16, seat order, no e-mail).
- Concurrency: two Join presses for the last seat; two I won presses (the second gets "already has a result").

## Approaches considered

- **A. HTTP interactions inside the Rails app (chosen)**: no extra server, Discord signs every request, works with
  Kamal as is; cannot see messages or role changes as they happen (not needed: roles come with each command).
- B. A gateway bot (discord.rb) as a second process: sees everything live, but a process to keep up, a second
  container and more to secure. Not needed for commands and buttons.
- C. Third-party bot (SpellBot/TopDeck): no league rules, no Grindin data. Rejected.
