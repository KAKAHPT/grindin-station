# My decks: see the cards (2026-12-09)

Owner's request: on My decks, pick a deck and see its cards like on Moxfield, with several views to switch between.
Only the view changes; nothing is edited. Approved on the mock-up `public/zz-decks-layout.html` (never committed).

## What the owner decided

- Computers only (640 px and up). Phones keep My decks as it is: no button, no panel.
- The page opens as today: the deck cards, none open. Each ready deck gets a **View cards** button beside
  **Refresh** (Remove stays in that row); **Open on Moxfield** moves to its own row under them.
- View cards opens the cards **under the deck cards**, full width. The deck cards never change size or look; the open
  one only gets a white ring with a soft glow, and its button reads **Hide cards** (it closes the panel, as do
  ✕ Close and Escape). Clicking another deck's View cards switches the panel.
- Four views in a switch styled like the Moxfield link box (grey, thin edge, black shadow; the open view white):
  **Stacks** (overlapping columns by type), **Mana value** (columns 0 to 7+, each headed by the real mana symbol and
  its card count; no bar chart), **Grid** (pictures by type), **List** (rows by type with the mana cost).
- Real mana symbols everywhere, never coloured dots.
- A large preview of the card under the mouse at the right of the cards (sticky), starting with the first commander.
- Summary line: cards, lands, average mana value (lands left out), colour identity.

## How

- `Moxfield::Client` keeps, per card, `scryfall_id` (uuid shape only), `cmc` and `mana_cost` (only `{…}` symbols; a
  two-faced card takes its front face's cost). Same single Moxfield call; older decks get them on their next Refresh
  and until then show names without pictures or costs, with a note saying so.
- Opening a deck never calls Moxfield: `GET /decks/:id/cards` (the player's own ready deck) renders the panel into a
  turbo frame from the stored snapshot. Card pictures and mana symbols are hotlinked from Scryfall
  (`cards.scryfall.io`, `svgs.scryfall.io`), like the commander arts, and load lazily; the server sends no images.
- Stimulus `deck_cards` marks the open deck, swaps the button label, switches views (the last view is remembered in
  localStorage), fills the preview, closes.
