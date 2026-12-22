# Player names with the Discord name (owner, 2026-12-22)

## Why

Players meet in Discord to play: the organizer wants people to find each other there easily, so an event can show
each player's Discord name next to, or instead of, their name.

## What the owner decided

- A setting on each tournament's Settings and each league's form, "Player names": **Name** (default, as today),
  **Discord**, **Name / Discord** ("Ricardo Silva / kakah").
- The organizer's choice shows everywhere in that event: standings, pairings, bracket and byes, My table, the
  Player path, the TV screen, the league's tables, games and standings, and the event's Organizer mode pages.
- A player who has not linked Discord shows their name.
- The Discord name is kept up to date automatically.

## My calls (approach)

- **One place decides the name**: `EventParticipant#name` returns the event's label; `EventParticipant#real_name` is the
  account's name. Every page of the event already reads `participant.name`, so nothing is missed; the few places that
  must keep the real name switch to `real_name`: the exports (EventLink reporting, CSV, Melee), the guest-name
  uniqueness check, and the feed's result post (it lives outside the event). Profiles, rankings, circuits, Road and
  Euro read `player.name` and stay as they are.
  - Considered: a helper called from every view (60+ places, easy to miss one) and a column copied per participant
    (stale on every rename). Both rejected.
- **No extra queries per row**: the event's mode and its players' Discord names are read once per event per request
  (`Current.player_names`), one query each; with Name nothing is read.
- **The Discord name** is the Discord username (unique, the one shown on a profile), from the account's Discord sign-in
  (`identities.name`).
- **Kept up to date**: every Discord sign-in or link writes the current username; and `Discord::RefreshNamesJob`
  (hourly, and at once when an organizer picks Discord or Name / Discord) asks Discord for the current username of the
  players of events that show it (not finished, or finished in the last 7 days), each at most once every 12 hours
  (`identities.name_checked_at`), through the bot's token (`GET /users/:id`); it stops at Discord's rate limit and
  does nothing without the token.
- **Search**: the standings search finds a player by name or Discord name.
- **Privacy**: the privacy page and the account's Discord sign-in text say an event may show the Discord name.
- Layout and names only: no result, pairing, ranking or export changes.

## Not in it

The stream kit is not touched (it reads the feeds, which follow `participant.name` like the pages).
