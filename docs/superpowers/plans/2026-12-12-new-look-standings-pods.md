# New look: standings, pods, My table, organizer tables (2026-12-12)

Owner's picks from the mockups (`tmp/standings-mockup/`, not committed), approved in chat 2026-12-12 ("Aprovadíssimo"),
built all at once (owner: "construirmos tudo de uma vez").

## What the owner chose

- **Standings** (tournament and league): option 3 "thin lines". Graphite card, no stripes, a thin line between rows,
  rows 54 px; before the name the player's picture (initial disc without one), the pronoun tag after the name, the
  commander under it. Search box always at the right (computers); event tab labels lighter (#d6dbe0). The league keeps
  its own columns, 20 a page, the pager; the phone "+" details stay as they are.
- **Pronouns**: a fixed list, chosen on the account page (`users.pronouns`, blank = none). Shown as a small tag after
  the name in standings, pods, My table and the organizer tables.
- **Pods**: option 4. The same graphite card; the seat number as a badge on the picture's corner; the state as a
  coloured word (Playing green, Finished white), no dot; the viewer's table with a lighter edge and "Your table".
  One design for tournament pairings and league tables.
- **My table**: option A, the pod card bigger: round and time left at the top, the table number large, the four
  players in a list with picture, seat badge, pronoun and commander. I won / Draw 64 px tall at 18 px on computers,
  Open clock 56 px.
- **Organizer side**: the option 4 card on the round page, the Judge Center (tournament and league) and the league
  desk's Tables, keeping every tool (trophy pick, swap, penalty, Won, ⋯ menu, marks, Call, +5 min, Draw, Cancel table).
  Staff always see the commander.
- **Commanders on public pages**: unchanged rule: shown only with the organizer's `show_commanders_in_standings`
  (the owner did not pick the three-choice setting; my default, kept for a later PR).

## How

1. `users.pronouns` (string, null) + `User::PRONOUNS` (`he_him she_her they_them he_they she_they any`), inclusion,
   account select, labels `pronouns.<key>` en/pt/es. Test: model + account controller.
2. One partial for the player block, `shared/_who` (picture or initial, optional seat badge, name html, pronoun tag,
   optional "You", optional commander), helper `who_block`. Pictures preloaded where the lists load.
3. Use it in: tournament standings row, league standings row, public pod card, league table card and cut pod, My table
   (tournament and league), organizer pod state, Judge Center table, league desk tables.
4. CSS: unlayered rules at the end of `app/assets/tailwind/application.css` (`.sx-*`, `.px-*`), overriding the old
   striped greys for `[data-standings-card]`, `[data-league-standings]`, `[data-pairing-table]`, `.game-card`,
   `#my_table`, `[data-judge-table]`, `[data-pending-table]`, organizer pod cards.
5. Tests: existing data attributes kept (`data-seat`, `data-winner`, `data-me`, `data-name`, …); colour tests updated
   to the new values; new system test for the who block (picture, badge, pronoun, commander rules) on each page.

## Review focus

- A player without an account (guest) or without a picture: initial disc, no pronoun, nothing broken.
- Long names and commanders on a 360 px phone: cut with an ellipsis, nothing scrolls sideways.
- 1v1 events: no seat badge, scores still shown.
- Commander hidden on public pages when the organizer's setting is off; always on organizer pages.
- Live broadcasts (pods, My table) render the same partial without request helpers that are missing in jobs.
