# Organizer dashboard: design

Date: 2026-12-01. Owner's decisions are marked **(owner)**; the rest are my calls and can be changed.
Approved prototype: option B (`tmp/mockups/organizer-dashboard.html` was the four options; option B was refined with the owner).

## Why

Organizer mode opens on "My tournaments", and its lists (tournaments, leagues, circuits) have no navigation between
them: an organizer who comes from /circuits lands on the circuits list and cannot see or start anything else. The
owner wants one place, at the entrance, with the counts, the next events, the organizer profile, and a menu to reach
and create every kind of event.

## Goals

- **Entrance** **(owner)**: the Organizer mode button opens the dashboard, except on the page of an event the viewer
  manages (tournament or league), where it opens that event's organizer page as today.
- **Left menu (option B)** **(owner)**, the same on the dashboard, the three lists, the circuit pages and the
  organizer profile editor; on phones it becomes a strip above the page:
  - Dashboard (named in the site's language: Painel / Dashboard / Panel) **(owner)**
  - "My events": Tournaments, Leagues, Circuits, each with its count and a "+" that opens the create form **(owner)**
  - Organizer profile
  - Icons before every name **(owner)**; a paused module has no line.
- **Dashboard** **(owner)**: no page title **(owner)**; small count pills at the top (tournaments, leagues,
  circuits, each leading to its list) **(owner)**; "Up next" (current and upcoming events, each leading to its page);
  the organizer profile card with "Edit profile".
- **Clicking an event** **(owner)**: a tournament or league opens its existing organizer page (overview, roster,
  rounds, judge center, invitations, staff, settings), unchanged. A circuit opens its organizer page (the Points card
  already built), which sits inside the dashboard with the left menu **(owner)**.
- **New tournament** keeps its format list tied to the modules (Commander / cEDH only while 1v1 is off) **(owner)**.

## Non-goals

- Changing the tournament or league organizer pages (their tabs stay as they are).
- New statistics beyond the counts and "Up next"; a to-do list; changes to the create forms.

## Approaches

1. **Shared organizer layout with a sidebar partial** (chosen): one `organizer/_sidebar` rendered by the dashboard,
   the three lists, circuit pages and the profile editor through a `content_for`; a new `Organizer::DashboardController`
   becomes `organizer#root`. Small, reuses every existing page.
2. A separate dashboard app section with its own copies of the lists. Duplicates pages, rejected.
3. Sidebar on every organizer page, event pages included. Crowds the event tabs the owner wants unchanged, rejected.

## Design

- `Organizer::DashboardController#show` (root of `/organizer`): counts of the organizer's tournaments, leagues and
  circuits (modules on only), "Up next" = their current or upcoming tournaments and leagues by start, up to 5.
- `organizer_path_builder`: from a tournament or league page → that event's organizer page (as today); from anywhere
  else → the dashboard (no more mapping /circuits → organizer circuits).
- Sidebar partial: links, counts, "+" links to `new_organizer_*_path`; active line by controller.
- The Create menu (#234) stays on the lists.
- Staff who organize nothing (only work events as staff) keep reaching their events; their dashboard shows only
  "Up next" of the events they work, no "+".
- en/pt/es copy.

## Left to the builder

Exact counts query, icon names (Phosphor, as the rest of the site), phone strip styling, test layout.
