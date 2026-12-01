# Organizer dashboard Implementation Plan

**Goal:** Organizer mode opens on a dashboard with a left menu (option B); the menu frames the lists, circuit pages
and the organizer profile editor; the Organizer mode button opens the event's organizer page from a tournament or
league page and the dashboard from anywhere else.

**Spec:** `docs/superpowers/specs/2026-12-01-organizer-dashboard-design.md`

## Global Constraints

- Tournament and league organizer pages (show, rounds, roster, settings…) are not touched.
- A paused module (leagues, circuits, organizers) has no menu line, no count, no pill.
- Staff who organize nothing: no "+" and no counts of things they cannot create; "Up next" lists the events they work.
- en/pt/es copy; Dashboard = "Painel" (pt), "Dashboard" (en), "Panel" (es).

## Review Focus

1. From a public tournament page of an event the viewer does not staff, the button must not lead to a page that
   refuses them: dashboard instead.
2. Counts and "Up next" only show events the viewer organizes or staffs, never someone else's.
3. Query count of the dashboard stays fixed (no N+1 over "Up next").

### Task 1: Dashboard and root
- `Organizer::DashboardController#show` (`public_actions :show`), `root "dashboard#show"`.
- `OrganizerSidebarHelper#organizer_counts -> {tournaments:, leagues:, circuits:}` (memoized; paused modules and
  non-organizers' circuits absent); `#organizer_up_next -> Array<Event>` (tournaments and leagues staffed_by the
  viewer, not finished/canceled, by start, 5).
- View `organizer/dashboard/show`: pills, Up next (links to `organizer_tournament_path` / `organizer_league_path`),
  profile card ("Edit profile" → `edit_organizer_about_path` when the organizers module is on, else account page).
- Tests: `test/controllers/organizer/dashboard_test.rb` — organizer sees pills with counts and Up next linking to the
  organizer pages; another organizer's events absent; paused circuits hides the pill; staff-only sees Up next of the
  event they work and no "+"; query count fixed with 5 events.

### Task 2: Left menu frame
- `organizer/_frame` (render layout) with `organizer/_sidebar`: Dashboard, Tournaments, Leagues, Circuits (count +
  "+"), Organizer profile; icons; active line by controller; strip on phones.
- Wrap: dashboard, tournaments/index, leagues/index, circuits index/show/new/edit, about/edit.
- Tests: each wrapped page has `[data-organizer-sidebar]` with the active line; tournament organizer page has none.

### Task 3: Organizer mode button
- `organizer_path_builder`: in organizer mode unchanged (back to the public twin); else the organizer page of the
  tournament/league in view (public show, its rounds, or `/t/:slug`) when the viewer has a staff role on it; else
  `organizer_root_path`.
- Tests: helper/integration — from /circuits → `/organizer`; from a staffed tournament page → its organizer page;
  from a tournament the viewer does not staff → `/organizer`.

Then: full suite, rubocop, PR, staging.
