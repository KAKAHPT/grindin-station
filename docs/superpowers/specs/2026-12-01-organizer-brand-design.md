# Organizer name, logo and banner: design

Date: 2026-12-01. Owner's decisions are marked **(owner)**.

## Why

An organizer page shows the person's player name and photo. Organizers run events under their own brand (Fábio
Batista runs "Coimbra Cup"), so the organizer profile needs its own name, picture and banner **(owner)**, and that is
what the organizers list and every "organized by" show **(owner)**.

## Goals

- Organizer profile editor (Organizer mode → Organizer profile): **Organizer name**, **logo** and **banner**, each
  optional **(owner)**.
- Wherever the organizer is shown — `/o/:handle`, the organizers list (its A–Z order and its name search), "organized
  by" on circuits and events, the feed's organizer filter, printed sheets, the dashboard's profile card — the
  organizer name replaces the person's name; logo and banner replace photo and banner.
- Blank falls back to what shows today (player name, photo, the banner set on the account page): nobody loses
  anything.
- The player profile `/p/:handle` keeps the person's name, photo and banner.

## Non-goals

- A separate address (`/o/coimbra-cup`): `/o/:handle` stays.
- Removing an uploaded logo or banner (as today for the account's pictures).
- Admin pages keep the person's name (they manage people).

## Design

- `event_organizers.name` (string, null), `EventOrganizer` `has_one_attached :logo` (variants thumb 96, profile 256)
  and `:banner` (card 800×300, wide 1600×400), same types and sizes as the user's (`User::AVATAR_TYPES`, 2 MB / 4 MB).
- `EventOrganizer#name` = own name (stripped, max 80) or the user's name; `#picture` = logo or the user's avatar;
  `#cover` = banner or the user's banner. `#initials` from `#name`.
- About editor: name field, logo and banner pickers saving to the organizer (the banner no longer writes the
  user's banner).
- Organizers list: order by `LOWER(COALESCE(NULLIF(event_organizers.name, ''), users.name))`; search matches either.
- en/pt/es copy.
