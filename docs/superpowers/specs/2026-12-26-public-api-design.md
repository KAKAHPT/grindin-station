# API for organizers' sites

2026-12-26. Owner's request; the nine drawings were approved the same day. Module `api`, off on the real site.

## Why
Other organizers want their tournaments, leagues and circuits on their own sites. For them it is information always up
to date; for Grindin Station it is a link back from each of those sites.

## What must not change
- The addresses that exist (`/api/v1/events|organizers|leagues`, no key, 120 a minute per address) answer byte for byte
  as today without a key, module on or off: cedhpt.com and the Stream Kit read them. One header is added, `Vary:
  Authorization`: Thruster keeps the keyless answer for 30 s and would hand it to who comes with a key.
- Tournaments, pairing, results: nothing here writes to them. The API only reads.
- With the module off: no menu line, no page, no sentence; new addresses are 404 and keys do nothing.

## Rules of the owner
- Only public information of tournaments, leagues and circuits. Never e-mail, contacts, or an organizer's details beyond
  the public name and @. A player is the name (and commander) the event's page already shows.
- A player whose profile is `public` may also come with what `/p/:handle` shows a visitor: link, @, country, team,
  results (only with "Results on my profile" on). `participants` and `private`: only the name. Read at each request.
- The players' internal ids are not given to who comes with a key.
- Two controls: the module, and the switch "Organizers can ask on the site" (off at first: ask by e-mail).

## Approaches considered
1. **Keys on the same addresses (chosen).** `Authorization: Bearer gs_…` on `/api/v1/...`; without it, today's answer.
   One set of addresses and feeds; what is new is added only with a key.
2. A second version `/api/v2`. Clean, but two copies of each feed to keep equal.
3. No keys, everything public. Simplest, but no control nor numbers, which is what the owner asked for.

## Data
- `api_keys`: `name` (≤ 80), `site` (web address, ≤ 200, optional), `event_organizer_id` (optional, unique: one row per
  organizer, used again), `digest` (SHA-256, unique, nil until the organizer makes the key), `last4`, `made_at`,
  `ends_on`, `revoked_at`, `created_by_id`. Taking away, and giving again, clear digest, last4 and made_at: an old key
  never comes back.
- `api_key_uses`: `api_key_id`, `day`, `count`; unique on both; one upsert per request; days over 30 go in
  `Admin::TrimJob`.
- `event_organizers`: `api_asked_at`, `api_declined_at`, `api_ask_site`, `api_ask_text` (≤ 500).
- `site_settings` `api_ask_on_site`: the switch, in Admin → API only.

A key is `gs_` and 32 random letters and digits. Only its digest is kept. It is shown once, in the answer to the press
that made it (turbo stream, `no-store`, `data-turbo-temporary`): never in the flash, which lives in a cookie.

## Behaviour
**ApiKey.for(token)**: the key in use with that digest, not past `ends_on`, whose organizer (if any) is not suspended,
blocked nor removed.

**Reading with a key** (`Api::V1::BaseController`): only a bearer that starts with `gs_` counts as a key, anything else in
the header is ignored as today. Wrong, ended or taken away: 401 `{"error":"invalid_key"}`. From a browser page (`Origin`):
403 `{"error":"server_only"}`, or the key would be there for any visitor to copy. The limit (120 a minute) counts by the
id of a good key, else by address (invented keys share the address's 120). Every answer to a key is `private`, also after
`stale?`; its validator names the key. Uses are counted, 304s too.

**What a key adds**
- `events/:slug/standings` and `leagues/:slug/live`: each player without `id`, with `profile` (`nil`, or
  `{handle, url, country, team}`; `team` only with `teams` on).
- `organizers/:handle/events?past=1`: the events that are over, newest first, 24 a page (`page`), under today's filters
  (`Event.listed.not_suspended`, never draft or canceled).
- `organizers/:handle/circuits` and `circuits/:id/standings` (module `circuits`; `Circuit.shown`, organizer not suspended
  nor removed; the circuit's events `listed_in` it), and `players/:handle`: a public profile and, with "Results on my
  profile" on, its finished events: name, link, kind, date, place, players, record, made the cut, and the commander only
  where the event shows commanders. Never a decklist. These need a key: 401 `{"error":"key_needed"}` without one.

**Box to paste** `/embed/o/:id` (next events; the organizer's id, since an @ can change hands), `/embed/t/:slug`,
`/embed/leagues/:slug`, `/embed/circuits/:id` (standings): own layout and stylesheet, no key, no script, no cookie, no
session, `frame-ancestors *`, no `X-Frame-Options`, not indexed, links in a new tab, `?lang=en|pt|es`, "Powered by Grindin
Station". It finds things as the API does (`at_link`, 404 when `hidden_from_public?`, an older link answers with no
redirect), never as the pages do (they show a draft to its staff). Each also needs its own module. With no events it says
so.

**Organizer mode → API**: the box (only what has something to show, the code, Copy, See it) and the key, first that fits:
key in use (ends in, made on, last use; How to use it; Change key) > access given (Create key) > waiting > declined until
a day > "ended on" or "taken away" when there was one, then the form (switch on) or the e-mail. Create works only while
there is no key; Create and Change run under the row's lock and refuse a key no longer in use.

**Admin → API**: the switch (it refuses new requests; those waiting stay), the requests (Give access / Decline; may ask
again after 30 days, as the Stream Kit), Create key, and the keys with last use, uses in 7 days, until when, and Take key
away. "For whom" is a name, and the admin sees the key once; or an organizer's @, which is the same as Give access (the
organizer makes the key, the admin never sees it). An @ of nobody is refused. Overview row `api_requests`.

**Developers** `/developers`: the addresses, the header, the rules. Linked from the organizer's page and in the sitemap.

**Sentences** (module on): under Profile visibility on the account, and on the privacy page.

Bell (group `site`, subject the EventOrganizer): `api_asked` (admins), `api_given`, `api_declined`, `api_taken`
(organizer). Audit: `api_key_created`, `api_key_changed`, `api_key_taken`, `api_asked`, `api_given`, `api_declined`,
`api_asking_switched`. Never the key itself.

Removing an account takes its key away and clears the request.

**On staging**: the gate takes the Authorization header for itself, so it lets a `Bearer gs_…` GET through to the API
(which refuses a wrong key); the box is tried in a frame on a page of staging itself.

## Not now
Writing through the API, keys for players, webhooks, metagame, scopes per key.
