# Site Metagame page (2026-12-11)

**Owner:** "Devemos ter uma página também, que é do metagame. Cada torneio que termina descarrega para lá as informações." "Isto seria também um módulo." Picked option B "Pódio" of three mockups, approved on a computer screen ("Está incrível, pode mandar para o staging").

## What it is

`/metagame` (module `metagame`: off on the real site, on in test and staging; Admin → Modules). One public page adding up every finished, visible, multiplayer (Commander / cEDH) tournament. Leagues and 1v1 are not counted.

## Approaches considered

1. **Add up on request from per-tournament summaries kept in the cache** (chosen): no new table, always right after a result is corrected (the key holds the tournament's and its entries' last change), one tournament computed once.
2. A table filled when a tournament finishes: faster on a huge site, but one more thing to rebuild on reopen, corrections and removed accounts. Not needed at today's size.
3. Compute everything on every request: simplest, too slow with many tournaments.

## Page (option B)

- Short list banner, then filters: period (each year with a tournament, Last 3 months, All time; default = the latest year), country, size (20+, 50+, 100+ players), and the selection's totals (events, decks, commanders, games) at the right.
- Most played commanders: podium of three art cards (2nd, 1st taller with a gold edge, 3rd), each with share, decks, win %, top cut %, colour symbols and the change since the period before; boxes for places 4 to 9; the whole table behind "All commanders".
- Beside it: Latest champions (six newest winners who registered a commander, linking to that tournament's Metagame tab) and Colours (decks by colour identity).
- Most played cards: ten art tiles, fifty more behind "See more cards". Share = of the frozen decklists in the selection; private lists count, never shown by owner.
- Phone: one column; first place across, second and third side by side under it; boxes one per row; champions and colours under the commanders; cards two per row. Nothing scrolls sideways.
- Motion: podium cards lean to the mouse (`tilt`), numbers count up (`count-up`); still for reduced motion.

## Rules

- Share = decks of that commander ÷ decks with a commander. Partners in either order are one row.
- Change = share now − share in the period of the same length right before (previous year; the three months before); none for All time or when nothing was played before.
- Win % = games won ÷ games played; top cut % = entries that made the cut ÷ entries.
- Colours come from Scryfall's colour identity, kept on `commander_arts.colors` (null = not looked up yet; arts found before are looked up once more and keep their picture if the second lookup fails).

## Code

`Metagame::Site` (`app/queries/metagame/site.rb`), `SiteMetagameController`, `site_metagame/show`, `SiteMetagameHelper`, CSS `.sm-*`, texts `site_metagame.*` (en/pt/es). Tests: `test/queries/metagame/site_test.rb`, `test/controllers/site_metagame_controller_test.rb`, `test/system/site_metagame_test.rb`.

## Not built

Leagues in the numbers, a commander's own page, trends over time, card filters by commander.

## Addendum: a circuit's Metagame tab (owner, 2026-12-11)

"Os circuitos têm uma tabzinha também… a meta de todos os torneios daquele circuito. Aproveitamos o mesmo layout."
The circuit banner gets a glass Circuit | Metagame switch (top right; under the name on a phone). The tab
(`/circuits/:id/metagame`) is the same page body over the circuit's own finished cEDH tournaments, under a short
banner, opening on all time (a circuit is one season). Same module: off with `metagame` (no switch, 404).
