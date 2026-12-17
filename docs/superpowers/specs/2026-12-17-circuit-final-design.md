# Circuit final: top X invited to a final tournament (design, 2026-12-17)

## Intent

Many circuits end with a cut: the top 40 (or another number) of the standings play one final event. The organizer
needs to say so in the circuit's settings, pick which of their tournaments is that final, and, once the circuit's
events are over, invite the top X from the circuit page. When someone cannot go, the organizer (or the player) takes
them out and the next player in the standings takes the place.

Owner's words (2026-12-17): in the circuit's settings choose whether the champion is first of the standings or a
final event follows; with a final, set how many are invited and pick an existing tournament as the invitation-only
final; once the circuit closes, send the invites from the circuit's page; if some cannot go, invite the players below.
Owner's answer: **with a final, whoever wins the final is the circuit's champion.** Details can be adjusted later.

## Goals

- A circuit setting: how it ends, `standings` (default, today's behaviour) or `final`.
- With `final`: the number of places X (1..512) and the final tournament (one of the organizer's own tournaments,
  not canceled, not an event of this circuit). Linking it turns its Invitation only on.
- On the organizer's circuit page, a Final section: the top X of the standings as the seats, each with its state
  (to invite, invited, registered, can't go, taken out), Invite N (every seat not invited yet), Take out a player,
  Put back.
- Invites only once every circuit event (canceled left out) is finished; before that the list shows as provisional.
- An invited player can answer "I can't go" on the final's event page; their seat passes to the next player and
  the final's organizers get a bell notice.
- The champion: with a final, the winner of the final (final position 1) once it is finished. The circuit card
  (option B), the public circuit page and the organizer's page say so.

## Non-goals

- No new invitation system: the site's `EventInvitation`, `Event#invitation_only`, `InvitationsMailer.invited`,
  `Registrations::Enroll` (`NotInvited`) and the event's Invitations tab stay as they are and are reused.
- The final never adds circuit points: it is linked to the circuit, never joined as a circuit event.
- Nothing is sent without the organizer's click (no automatic invite of the next player).
- Leagues are never finals.

## Anti-goals (a failure even if it works)

- Anything existing changes: a circuit that ends by standings looks and behaves exactly as today; invitations of
  events that are not finals behave exactly as today (except the new "I can't go", which any invited player of an
  invitation-only event gets).
- Points or standings of the circuit move because of the final.
- A player is invited twice, or a seat is counted twice, under two clicks at once.
- The phone breaks: every new piece is checked at 390 and 360 px.

## Constraints

- Rails 8.1, Postgres, Turbo, Tailwind 4, Herb; en/pt/es key for key; monochrome + gold #e9d58c; no emoji; TDD.
- Module `circuits` (feature switch): routes inside its `constraints` block.
- Organizer actions: the circuit's owner organizer only (`Circuit.for_organizer(current_organizer)`), as the other
  circuit actions. Audited.
- The final tournament may also be a normal event of another circuit; it may never be an event of this circuit, and
  `Circuits::Join` / Add existing event refuse joining a circuit whose final it is.

## Approaches considered

1. **Link a final tournament, reuse event invitations (picked).** Three columns on `circuits`, one small table for
   taken-out players, one column on `event_invitations`. Every invite is a normal invitation of the final; the
   tournament's own Invitations tab keeps working (wildcards).
2. **Join the final to the circuit as a flagged event.** Fewer links, but every place that reads a circuit's events
   (points, standings, cards, counts, Road sums) would need to skip it: a wide, risky change.
3. **Create the final event automatically from the circuit.** The owner chose "add an existing tournament"; creating
   one duplicates the tournament form.

## The design

### Data

- `circuits.ending` string, not null, default `"standings"` (`standings | final`).
- `circuits.final_event_id` uuid, FK to `events`, `on_delete: :nullify`, unique index.
- `circuits.final_spots` integer (nil unless `final`; 1..512).
- `circuit_final_removals` (circuit_id, player_id, removed_by_id user, timestamps; unique [circuit_id, player_id]):
  players the organizer took out of the final list.
- `event_invitations.declined_at` datetime: the invited player said they cannot go. A declined invitation does not
  let them register (`Event#invited?` counts only invitations not declined). Inviting again from the Invitations tab
  clears it.

### Settings (circuit New / Edit form)

A section "How the circuit ends": two choices, "First of the standings is champion" / "A final event decides the
champion". With the final: "Players invited" (number) and "Final tournament" (select of the organizer's own
tournaments, not canceled, not in this circuit, newest first). Validation: with `final`, both are required, X in
1..512, the event a Tournament of the same organizer, not in this circuit. Saving links it and turns the final's
`invitation_only` on (audited `circuit_final_set`). Choosing standings again clears `final_event_id` and `final_spots`
(the invitations already sent stay on that tournament).

### The final list (`Circuits::FinalList`)

From `circuit.standings` (ranked) in order: a player is **out** when taken out (removal row), when their invitation
to the final is declined, or when they have no usable account (guest, removed). The first X players not out are the
**seats**. Each seat's state: `registered` (an entry in the final, any state but dropped), `invited` (an invitation not
declined), `to_invite`. Also listed: **out** players (reason `removed | declined | no_account`) among the places down
to the last seat, and any player of the standings below the seats who still holds an invitation (`also_invited`), so
nothing sent is hidden. `ready?` = the final is set and every circuit event (canceled left out, at least one) is
finished. One query for the standings, one for invitations, one for entries, one for removals.

### Organizer page (Final section)

Shown only when `ending == "final"`, in the page's section nav after Points ("Final"). Head: the final tournament's
name, date and a link to its organizer page; "Top X". While not ready: "N events still to finish · provisional list".
The seats as rows (place, picture, name, points, state word coloured: to invite grey, invited amber, registered green),
each with Take out (not for registered players: they drop from the final's roster themselves or by the organizer).
Under them the out players (reason word; taken-out ones with Put back) and also-invited ones. Button **Invite N**
(N = seats `to_invite`; hidden when 0 or not ready). Phones: one column, buttons under the name.

Routes (organizer, circuits constraint): `POST /organizer/circuits/:id/final/invitations` (invite the seats to
invite), `POST /organizer/circuits/:id/final/removals` (`player_id`), `DELETE /organizer/circuits/:id/final/removals/:id`
(`id` = player id). Controller `Organizer::CircuitFinalsController`; services `Circuits::Final::Invite`
(`create_or_find_by` per user, `invited_by`, `InvitationsMailer.invited(...).deliver_later` only for new ones;
refused `not_ready | no_final`), `Circuits::Final::Remove` (refused `registered`; destroys the player's not-declined
invitation to the final), `Circuits::Final::PutBack`. Audited `circuit_final_invited` (count), `circuit_final_removed`,
`circuit_final_put_back`.

### Player side

On an invitation-only event page, an invited player not registered sees, beside Register, **I can't go**
(`PATCH /tournaments/:id/event_participants/decline_invitation`): sets `declined_at`, bell notice to the player
(`flash.bell`), and a notification `invitation_declined` (group `ticket`) to the event's organizers (`Notify.organizers`).
A declined player sees "You said you can't go" instead of Register.

### Champion

`Circuit#final?` (`ending == "final"`), `Circuit#final_champion` (the final's participant with `final_position == 1`
once it is finished). `Circuits::CardFacts`: with a final, the strip is the final's winner (Champion) once the final
is finished; while it is not finished and the circuit's own events are all over (state over), the strip is the final
("Final · town · day", `[data-circuit-final]`); otherwise as today (Leader / next event). Public circuit page: a Final
line in the info card (the tournament, Top X, the champion once played). Organizer page: the Final section's head says
the champion once played.

## Calls made after the builder check (mine, 2026-12-17; the owner said details can be adjusted later)

1. **One final per circuit, one circuit per final**: `circuits.final_event_id` has a unique index; a tournament that
   is already another circuit's final is not offered and is refused (`taken`). Two circuits sharing invitations would
   tangle seats and refusals.
2. **Changing the final after invites**: allowed. The old tournament keeps its Invitation only setting and the
   invitations already sent (nothing is taken back silently); the new one is turned to Invitation only and its list
   starts at "to invite". The form's help says so. Taken-out players stay taken out (they belong to the circuit).
3. **States**: Invite N needs the final open for registration (`registration_open`), refused `final_not_open` with
   "Open registration on the final first" (a draft final is hidden and the e-mail link would answer 404). "I can't go"
   shows to an invited player not registered and not declined while the final is `registration_open` or
   `registration_closed`.
4. **Player limit below X**: left alone; the Final section warns "The final has room for N players" when its limit is
   below X.
5. **A player who cancels their own registration in a final** is taken as "can't go": their invitation is marked
   declined, the seat passes on and the organizers get the same notice. Only for tournaments that are a circuit's
   final; every other event cancels exactly as today. The organizer's own roster removal does not decline (they use
   Take out).
6. **A final table that draws**: the champion is the final's `final_position == 1`, the same player the tournament's
   own standings crown with the trophy.

## Left to the builder

- Exact wording of the texts (en/pt/es), CSS class names (prefix `.cf-`), the order of rows inside the out list.
- Whether the select shows the event date beside its name.
