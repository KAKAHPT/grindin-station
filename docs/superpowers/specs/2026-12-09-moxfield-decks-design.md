# Moxfield decks: My decks, frozen registration copies, decklists after the event

Owner's decisions, 2026-12-09 (conversation and the mockups in `public/zz-mydecks.html`, never committed).

## Why

Players register with a Moxfield link today. Nobody can see what they registered: the link always opens
the current list, which the player may have changed since. Moxfield gave Grindin an API user agent
(2026-12-09), so the site can now read a deck and keep its own copy. The owner wants three things from it:

- players stop pasting the same link for every event: they keep their decks in **My decks** and pick one;
- the judges see exactly the list a player registered, frozen at the moment of confirming;
- after an event the decklists are public in the final standings, unless the player said no.

## Goals

- **My decks**: a private page for each signed-in player to add, refresh and remove Moxfield decks.
- **Registration** (tournaments and leagues): pick a deck from My decks or paste a link; see it; confirm it.
  Each registration keeps its own frozen copy of the deck.
- **Staff** see the frozen copy during the event (roster, Judge Center).
- **After the event** the copy is public in the final standings, inside the Player path, for players whose
  account setting allows it (on by default).

## Non-goals

- No other deck site (Archidekt, TopDeck…). Moxfield only, as today.
- No retro import of decks for events that already happened.
- No deck statistics, price, legality checks or card images beyond the commanders' art.
- No change to the 1v1 formats' rules beyond what is written here (they register a deck the same way).

## Anti-goals (a failure even if it works)

- **Moxfield's terms broken.** Their terms, in the e-mail that gave the user agent: no support from them;
  the feature free for every user, never behind a paid organizer tier; **at most one request per second**
  (else the IP is banned and the user agent revoked); the user agent secret, never shared and never sent
  to a browser. Staging and production share one IP, so their requests add up.
- **A page that waits for Moxfield.** No page ever calls Moxfield while it renders.
- **A decklist public too early.** Nobody but the event's staff sees a registered list before the event is
  finished.
- **Registration blocked by Moxfield.** If Moxfield does not answer, players can still register as today.

## Constraints

- The user agent is a server secret `MOXFIELD_USER_AGENT` (form `MoxKey; <key>`): Kamal `env.secret` in
  `config/deploy.yml` and `config/deploy.staging.yml`, `.kamal/secrets` and `.kamal/secrets.staging`, and the
  GitHub secret in both deploy workflows. The owner adds the GitHub secret themselves; it never passes through
  chat, the repository, logs, error pages or audit rows. Locally it comes from the developer's own
  environment (the owner's Mac keeps it in the keychain, item `grindin-moxfield-ua`). Unset or blank =
  import turned off, and the site behaves as today (link field + commander picker).
- Endpoint: `GET https://api2.moxfield.com/v3/decks/all/{publicId}` with the user agent as the
  `User-Agent` header. Without it Cloudflare answers 403 with an HTML page.
- Rate: one request at a time for the whole site, production at most one every **2 s**, staging one every
  **4 s** (together under 1/s).
- Free: no feature switch tied to an organizer tier; available to every signed-in player.
- Mana symbols are served from the site itself (SVG copies in `app/assets/images/mana/`: W U B R G C),
  not hotlinked. Commander art keeps coming from cards.scryfall.io, as the profile already does.
- Rails conventions of the repo (CLAUDE.md): service objects, Solid Queue jobs, Turbo Streams, en/pt/es.

## Approaches considered

1. **Fetch in the request** (the registration form calls Moxfield and waits). Simple, but a page waits on a
   third party, and two players at once already break the one-per-second rule. Rejected.
2. **Background import with one site-wide queue** (chosen). Every Moxfield request is a job on a queue
   that runs one job at a time and waits its interval after each call. Pages show "Importing…" and are
   updated by Turbo Stream when the copy is ready. Costs: a short wait for the player (seconds, longer on a
   busy registration day), and more moving parts.
3. **Browser fetch** (the player's browser calls Moxfield). Needs the user agent in the browser, which the
   terms forbid. Rejected.

## Design

### Data

- **`decks`** (My decks; one row per user and Moxfield deck): `user_id`, `moxfield_id` (the public id from
  the link, unique per user), `name`, `commanders` (array of names), `color_identity` (string, e.g. "WUBR"),
  `card_count`, `cards` (jsonb: `[{name, quantity, group}]`, mainboard, group = Creature, Planeswalker,
  Battle, Instant, Sorcery, Artifact, Enchantment, Land, Other by the front face's type line, `card.type_line`
  split on "//"), `sideboard` (jsonb, same shape; kept for 1v1 deck checks, my call),
  `commander_scryfall_ids` (for the art), `moxfield_updated_at` (Moxfield's `lastUpdatedAtUtc`),
  `imported_at` (when Grindin last brought it over), `state` (`importing | ready | failed`),
  `failure` (`unreadable | unavailable`), `refreshed_at` (for the one-per-minute limit).
- **Registration copy** on `event_participants`: `deck_snapshot` (jsonb: the same fields as a deck, frozen),
  `deck_snapshot_at`, `deck_id` (nullable, nullify on delete: the copy outlives the My decks entry).
  `decklist` keeps the Moxfield link; `commander` is filled from the copy's commanders (written straight,
  not through `commanders=`, so a commander not yet in `CommanderCard` still shows).
- **Player setting** `users.share_decklists` (boolean, default true): "Share my decklists when an event ends".
  Read live, so turning it off hides past events' lists too.
- **Event rule** `events.decklist_rule` (`player | organizer`, default `player`). `organizer` = the old rule
  (public only when the organizer had `show_decklists` on); the deploy marks every event already finished
  that day `organizer`. The `show_decklists` checkbox leaves the tournament Settings for `player` events.

### Import

- `Moxfield::Client` (`fetch(public_id)` → parsed deck or a typed failure). Maps: 200 → deck; 404 →
  `unreadable` (checked 2026-12-09: a private deck and a missing deck both answer the same 404 with a JSON
  problem body, so the site cannot tell them apart); Cloudflare HTML 403, 429, 5xx, timeouts → `unavailable`
  (retried with backoff, a few times, then failed). Never logs the user agent; WebMock in tests.
- `Moxfield::ImportJob(deck)`: one job class on its own queue, `limits_concurrency to: 1` with one key for
  the whole site, and after each request it waits the interval (2 s production, 4 s staging) before freeing
  the slot. Writes the deck, broadcasts its card (My decks) and any registration box waiting for it.
- Response shape (checked on a real deck, 2026-12-09): `name`, `format`, `visibility`, `publicId`,
  `publicUrl`, `lastUpdatedAtUtc`, `colorIdentity` (array), `boards.{commanders,mainboard,sideboard,companions}
  .cards` (a hash keyed by id; each entry `quantity` and `card.{name,type_line,scryfall_id}`). The test fixture
  is a trimmed copy of a real deck with the author's name replaced.
- Parsing: commanders board (one or two names; partners, backgrounds), mainboard grouped by type,
  `colorIdentity`, `lastUpdatedAtUtc`. A deck whose `format` is not commander is still accepted (1v1 events).
- Refresh: the player's Refresh button re-imports; at most once a minute per deck (button disabled with the
  time left). Removing a deck never touches registration copies.

### My decks page

- `/decks` (`DecksController`, signed-in only, the player's own decks; private).
- Entry in the viewer's picture menu, beside My events: "My decks".
- Add box: paste a Moxfield link → a card "Importing…" at once, replaced when ready.
- Each card: commanders' art (two halves for partners), name, commanders, mana symbols, card count,
  "Updated <date>" in **green** (brought over in the last 7 days) or **orange** (older), plain letters, normal
  weight, no box or dot (owner, 2026-12-09), Refresh, Open on Moxfield, Remove.
- Failed card: `unreadable` → "We could not read this deck. Check that it is Public or Unlisted on Moxfield
  and that the link is right, then try again." with Try again; `unavailable` → "Moxfield is not answering right
  now. Try again in a few minutes."

### Registration (tournaments and leagues)

- The decklist part of the event registration (`play/events/_registration`, `_you`, `event_participants`
  forms) and the league sign-up (`leagues/_deck_fields`): a select of the player's ready decks **or** a box
  to paste a link (which also lands in My decks).
- Picking a deck shows the preview: art, name, commanders, mana symbols, counts per group, "Last updated
  from Moxfield: <date>" in the same green/orange letters, Refresh.
- Under it, the note (en/pt/es): "Your decklist will be seen only by the judge team during the event." and
  "At the end of the event, your decklist will be made public." With sharing off the second line is "Your
  decklist stays private after the event (change this in your account)." linking to the account setting.
- Then: "Confirm that this is the deck you want to play. After submitting you will have to re-import the
  deck in order to make changes." The submit freezes the copy on the registration.
- Changing the deck later: same box, same deadlines as today (tournaments until the swiss starts, leagues
  until the league ends); a new confirm replaces the copy.
- Pasted link still importing: the box shows "Importing…" and the confirm waits for the copy (Turbo Stream).
- Fallback: import off, or the import failed as `unavailable`: today's link field and commander picker; the
  registration keeps the link without a copy.
- A deck that fails as `unreadable` (private or missing) is refused (owner, 2026-12-09, option A): the registration does
  not go through with it and shows the My decks message (check it is Public or Unlisted and the link is right, then try again). Today any
  link was accepted, which left judges with links they could not open.
- The My events ticket's decklist field (`shared/_event_ticket_panel`) uses the same deck box (my call), so a
  changed link never sits beside an old frozen copy.
- Staff adding a player by hand (roster Add player, league Players): paste a link; it is imported in the
  background straight onto that registration (no My decks entry for guests).

### Who sees a registered list

- During the event: the event's staff only. Roster Decklist and the Judge Center's Decklist open the frozen
  copy (a dialog with the list grouped by type), with the Moxfield link as a second choice.
- After the event (`finished`): everyone, in the **Player path** (the dialog a name opens in the final
  standings of tournaments and leagues): a **Games · Deck** switch; the Deck view shows the art, name,
  commanders, mana symbols, the list grouped by type, "As registered on <date>" and Open on Moxfield.
  Shown only when the player's `share_decklists` is on (`player` rule) or the organizer's `show_decklists`
  was on (`organizer` rule). The profile's event rows (`Profiles::History#decklist`) follow the same rule.
- A registration without a copy (older events, fallback) shows the link only, marked "Current version on
  Moxfield", under the same visibility rule.
- Guests added by staff and removed accounts have no account setting: their lists are never public (my call;
  they cannot choose).
- These visibility rules hold whether or not the import is on (my call): the player setting and the rollout do
  not depend on the secret.

### Rollout

- Deploy day, automatically and once: events already finished get `decklist_rule = organizer` (no notice);
  events not finished keep `player`, and each of their enrolled players with an account gets one bell notice:
  "When this event ends, your decklist will be public. You can turn this off in your account." plus, when the
  registration has a link but no copy, "Confirm your deck on the event page to freeze the list the judges see."
  (links to the account setting). No registration is imported on its own (owner, 2026-12-09, option A): each
  player confirms when they like, within the usual deadline; without a confirm the registration keeps the link
  only. The step runs once, guarded by a site setting so a second deploy does not repeat it. Events created
  later just follow the rule.
- Before production: the dress rehearsal on a copy of the production backup (migrations, the rollout step).
- Privacy page: say that decklists are read from Moxfield and when they become public.

## What is left to the builder

- Names of classes, partials, CSS classes and locale keys beyond the copy above.
- How the interval is enforced inside the one-at-a-time job (sleep after the call, or schedule the next job).
- Exact backoff numbers for `unavailable`.
- Layout details inside the existing look (the mockups are a guide; the owner reviews the real pages in
  Chrome before anything is merged).
