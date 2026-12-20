# Circuit calendar (owner, 2026-12-20)

## What the owner asked
"No banner apareceu tipo lá em cima um mini calendário (…) e cá em baixo nos next events (…) uma hipótese para mudar
para o modo calendário e depois podíamos mexer dentro do calendário." After the local mock (Nationals 2027): in the
banner only the dates of the next two events, at its right, very transparent, as if set into the picture, no black;
below, the calendar more transparent, no dots under the numbers (a day with an event is only a box), and nothing
listed under the calendar. Approved: "o calendário também ficou bom assim. Podes avançar".

## Design (approach chosen with the mock)
- **Banner** (public circuit page, Circuit view only, not Metagame): `circuits/_next_dates`, `[data-circuit-next-dates]`,
  at the banner's right (under the Circuit | Metagame switch when that shows; beside the name on phones): one tile per
  event, the next two still to come (not finished, end not passed, a real date: `date_tba` left out), weekday, day,
  month; the tile is a link to the event (`ticket_href`), its title the name and town. None to come: nothing.
- **Next events box**: its title holds List · Calendar (`[data-calendar-switch]`, buttons, List on first). Calendar
  (`circuits/_calendar`, `[data-circuit-calendar]`, Stimulus `circuit_calendar`): a month grid, Monday first,
  weekday names from the locale, ‹ › between months; the months run from the earlier of the first dated event and today
  to the later of the last one and today; it opens on the month of the next event (else today's). A day with events
  is a link to its first event (`[data-calendar-day]`), boxed in its tier colour, a small count when more than one,
  the names in its title; days already played are dimmed; today has a ring. No dots, no list under it. The box is more
  transparent while the calendar shows. The See all events foot stays in both views.
- Same events as the page lists (`@tournaments + @leagues`: listed, visible), so unlisted and hidden events never
  show. Pure view: no new query, no model change, nothing the organizer sets.
- Texts in en/pt/es under `lists.circuits.calendar`.

## Not in scope
Remembering the chosen view, a calendar on other pages, filters inside the calendar.

## Tests
`test/queries/circuits/calendar_test.rb` (next two, months, opening month, days), `test/controllers/circuit_calendar_test.rb`
(markup, pt texts, links, metagame has no dates), `test/system/circuit_calendar_test.rb` (switch, ‹ ›, phones 390 and
360 without sideways scroll, the switch and the dates never overlap).
