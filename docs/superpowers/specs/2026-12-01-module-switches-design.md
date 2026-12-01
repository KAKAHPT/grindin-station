# Module switches in the admin panel: short design

Date: 2026-12-01. Owner's decisions are marked **(owner)**.

## Why

The testers need to try each paused module (circuits, rankings, feed, teams, 1v1, organizer pages, …) on and off.
Today a module changes only by editing `config/features.yml` and deploying.

## Decisions

- An **Admin → Modules** page with one on/off switch per module, on **both** the real site and staging **(owner)**.
  Each site has its own database, so a switch on staging never changes the real site.
- `config/features.yml` stays the starting point; a switch set in the panel wins over it. Stored in `site_settings`
  (`module.<name>` = `"true"`/`"false"`), read once per request (`Current`), so 64 call sites cost one query.
- Every click is audited (`module_switched`: module, on/off).
- Turning a module off asks for confirmation first (the owner asked for "Tens a certeza?" on the real site; same on
  staging, one code path).
- Tournaments are not a module and have no switch: the live cEDH event cannot be hidden from this page.
- Off keeps hiding menus and answering 404 on the module's addresses; data stay, as today.

## Approaches

1. Database switch over the file default (chosen): instant, audited, per site, no deploy.
2. Edit the file and deploy (today): slow, needs Claude, both sites change together. Rejected by the owner's request.
3. ENV per site: still needs a deploy. Rejected.

## Left to the builder

Wording (en/pt/es), the page layout (same card/table look as Admin → Feed).
