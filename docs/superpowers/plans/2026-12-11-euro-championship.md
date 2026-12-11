# cEDH European Championship Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the cEDH European Championship module (public page, Eurostaff backstage, Admin Euro) in four phases, each shippable to staging alone.

**Architecture:** A module of its own behind the `euro` feature switch: tables `euro_*`, models under `Euro::`, public controllers under `Euro::`, backstage under `Eurostaff::`, admin pages under `Admin::Euro`. One policy object (`Euro::Access`) answers every "may this person do this" question; one service per write, each audited and notified. Nothing in existing modules changes except the registration points (features list, top bar, viewer's menu, admin nav, audit actions, notification groups, CSP, privacy, sitemap).

**Tech Stack:** Rails 8, PostgreSQL, Hotwire (Turbo + Stimulus), Tailwind 4 with unlayered `.eu-*` rules at the end of `application.css`, Active Storage, Minitest (+ system tests).

**Spec:** `docs/superpowers/specs/2026-12-11-euro-championship-design.md` (read it first; it is the authority). Visual reference: `public/zz-euro.html`, `public/zz-euro-staff.html` (untracked mockups: port from them, never commit them).

**This document:** Phase 1 is planned task by task. Phases 2–4 are listed with their tasks, files and interfaces; each gets its own step-level plan when the phase before it has been reviewed by the owner, because that review changes them.

## Global Constraints

- Feature name `euro`. On in `test` and `staging`, **off** in `shared` (the real site) in `config/features.yml`.
- Every route of the module sits inside `constraints(Features.constraint(:euro))`; every link to it inside `Features.on?(:euro)`.
- Not a member of the chain → 404 (`ActionController::RoutingError, "Not Found"`), as `Admin::BaseController` does. Never 403.
- Roles: `final_to`, `country_to`, `regional_to` (strings). No "representative". No "platform"/import anything.
- Permission keys (`site_settings` `euro.<key>`): `tos_submit_events`, `country_tos_add_regionals`, `tos_ask_tickets`, `final_to_changes_seats` (default **off**), `final_to_manages_roles`, `final_to_publishes_news`, `final_to_edits_page` (the others default **on**). A site admin is never limited by them.
- Required reason: 10 to 1000 characters, on send back, decline, and asking for more tickets.
- States are plain coloured words (`.eu-state`), never pills, never bold.
- en/pt/es key for key (`test/i18n_parity_test.rb`); a new notification kind gets a group in `NotificationsHelper::NOTIFICATION_GROUPS` (group `euro`); a new audit action goes in `AuditEvent::ACTIONS`.
- Ruby style: double quotes, `key: value` (no shorthand), frozen string literal, `params.expect`. Run `bin/rubocop` and `bin/brakeman --no-pager` before any push.
- Never commit `public/zz-*`. No push, PR or staging deploy without the owner's word; one branch per phase (`euro-phase-1`, …).
- Any rule about tickets (Phase 3) is written test first, refusals included.

## Review Focus

1. **Switch off:** with `euro` off, `/euro`, `/eurostaff`, `/admin/euro` and every sub-path answer 404 to everyone, admins included, and no page links to them. Test in Task 1 (`launch_phase_test`) and Task 4.
2. **Wrong person:** a signed-in user without a role opening `/eurostaff`, a country TO opening another country's page, a Final TO opening `/admin/euro` → 404. Tests in Tasks 3 and 5.
3. **Second country TO:** giving a country TO role for a country that already has one is refused with a readable error, not a 500 from the unique index. Test in Task 2.
4. **Role without an organizer account:** giving `country_to`/`regional_to` to an account with no `EventOrganizer` is refused with a readable error. Test in Task 2.
5. **Empty championship:** the public page with no events, no qualified players, no articles, no photos and no map coordinates renders without errors in en/pt/es and shows no empty boxes. Test in Task 7.

---

## Phase 1: Base

### Task 1: Module switch, routes skeleton, top bar tab

**Files:**
- Modify: `config/features.yml` (add `euro:` to `shared` false, `test` true, `staging` true), `app/models/features.rb` (`NAMES`), `config/locales/{en,pt,es}.yml` (`admin.modules.names.euro`, its description, `topbar.euro`), `config/routes.rb`, `app/views/shared/_topbar.html.erb`
- Create: `app/controllers/euro/pages_controller.rb`, `app/views/euro/pages/show.html.erb` (title only for now)
- Test: `test/integration/launch_phase_test.rb`, `test/controllers/euro/pages_controller_test.rb`

**Interfaces:**
- Produces: `Features.on?(:euro)`; `euro_path` → `GET /euro` (`Euro::PagesController#show`, `allow_unauthenticated_access`, layout `public`, param `tab` one of `overview about players metagame organizers`, unknown → `overview`).

- [ ] **Step 1: Failing tests.** In `launch_phase_test`: with the launch set, `get "/euro"` is 404 and the home page has no link to it. In `pages_controller_test`: `get euro_path` is 200 and the top bar has `a[href^='/euro']` with the text "European Championship"; with `Features.settings = Features.launch` it is 404.
- [ ] **Step 2: Run** `bin/rails test test/integration/launch_phase_test.rb test/controllers/euro/pages_controller_test.rb`. Expected: FAIL (unknown feature `euro` / no route).
- [ ] **Step 3: Implement** the files above. Top bar link label `t("topbar.euro")`, icon `trophy`, after Organizers.
- [ ] **Step 4: Run** the same command plus `test/controllers/admin/modules_controller_test.rb` and `test/i18n_parity_test.rb`. Expected: PASS.
- [ ] **Step 5: Commit** `Euro module: switch, /euro route and top bar tab`.

### Task 2: Championship and roles (tables and models)

**Files:**
- Create: `db/migrate/<ts>_create_euro_base.rb`, `app/models/euro.rb` (`module Euro; def self.table_name_prefix = "euro_"; end`), `app/models/euro/championship.rb`, `app/models/euro/role.rb`, `test/fixtures/euro/championships.yml`, `test/fixtures/euro/roles.yml`
- Test: `test/models/euro/championship_test.rb`, `test/models/euro/role_test.rb`

**Interfaces:**
- Produces:
  - `Euro::Championship.current` → the single row, created with defaults on first call (name "cEDH European Championship", seats 0). Columns: `name`, `season`, `city`, `country` (2), `venue`, `address`, `latitude`, `longitude` (decimal, nullable), `starts_on`, `ends_on` (date), `seats` (integer ≥ 0), `how_to_qualify` (text), `about` (text), `schedule` (jsonb array of `{ "day" => "2028-06-03", "title" => "", "lines" => [""] }`). Attachments: `logo`, `banner`, `photos` (many, at most 9); images only, banner/photos ≤ 4 MB, logo ≤ 2 MB (reuse `User::AVATAR_TYPES`, `User::BANNER_MAX_SIZE`).
  - `Euro::Role`: `user`, `role` (`Euro::Role::ROLES = %w[final_to country_to regional_to]`), `country` (2, required unless final_to), `region` (string, regional only), `event_organizer` (required unless final_to), `parent` (a country_to role, required for regional_to, same country), `tickets` (integer, default 0), `added_by` (User), `removed_at`. Scopes `active`, `final_tos`, `country_tos`, `regional_tos`; `Euro::Role.for(user)` → that user's active roles, highest first (`final_to`, `country_to`, `regional_to`); `#label` → e.g. "Country TO · Spain".
  - Validations: one active role per `[user, role, country]`; one active `country_to` per country (model validation with a readable error + partial unique index); country_to/regional_to need the user's `EventOrganizer`.

- [ ] **Step 1: Failing tests:** `current` creates then reuses one row; a 10th photo is refused; a second active country_to for "ES" is invalid with an error on `country`; a regional_to without a parent, or with a parent of another country, is invalid; a country_to for a user without an organizer account is invalid; `Euro::Role.for(user)` orders final_to first; a removed role is not in `active`.
- [ ] **Step 2: Run** `bin/rails test test/models/euro`. Expected: FAIL (uninitialized constant `Euro`).
- [ ] **Step 3: Implement** migration and models. Fixtures: one championship (Rome sample, seats 400), roles `final_to` (a plain user), `spain_to` (an organizer user), `catalunya_to` (another organizer user, parent `spain_to`).
- [ ] **Step 4: Run** `bin/rails db:migrate && bin/rails test test/models/euro`. Expected: PASS. Check `git diff db/schema.rb` only adds the two tables (do not commit a reordered schema).
- [ ] **Step 5: Commit** `Euro: championship and roles`.

### Task 3: Access rules and permission switches

**Files:**
- Create: `app/models/euro/permissions.rb`, `app/models/euro/access.rb`
- Test: `test/models/euro/permissions_test.rb`, `test/models/euro/access_test.rb`

**Interfaces:**
- Consumes: `Euro::Role.for(user)`, `SiteSetting`.
- Produces:
  - `Euro::Permissions::DEFAULTS` (hash key → boolean, as in Global Constraints); `Euro::Permissions.on?(key)` (unknown key raises); `Euro::Permissions.set!(key, on)`; `Euro::Permissions.all` → `{ key => boolean }`.
  - `Euro::Access.new(user, acting_as: nil)`: `#roles`, `#role` (the acting role: `acting_as` when it is one of the user's, else the highest; nil without roles), `#site_admin?`, `#staff?` (a role or site admin), `#final?` (acting final_to, or site admin without `acting_as`), `#country_to?`, `#regional_to?`, `#can?(action, subject = nil)` for Phase 1 actions `:manage_roles` (site admin, or final? with `final_to_manages_roles`), `:give_final_role` (site admin only), `:add_regional` (country_to? with `country_tos_add_regionals`; also whoever can `:manage_roles`), `:remove_role` with a role subject (site admin; final? with the switch, never a final_to role; a country TO only their own regional TOs), `:edit_page` (site admin, or final? with `final_to_edits_page`), `:change_seats` (site admin, or final? with `final_to_changes_seats`), `:admin` (site admin).

- [ ] **Step 1: Failing tests:** one test per line of the `can?` list above, each with the switch on and off, plus: a user with no role and not admin has `staff? == false`; a site admin without a role has `final? == true`; `acting_as` naming a role of someone else is ignored.
- [ ] **Step 2: Run** `bin/rails test test/models/euro`. Expected: FAIL (uninitialized constant).
- [ ] **Step 3: Implement** both classes (plain Ruby objects, no database of their own).
- [ ] **Step 4: Run** again. Expected: PASS.
- [ ] **Step 5: Commit** `Euro: access rules and permission switches`.

### Task 4: Admin Euro (overview, permissions, roles)

**Files:**
- Create: `app/controllers/admin/euro/base_controller.rb` (inherits `Admin::BaseController`), `overview_controller.rb`, `permissions_controller.rb`, `roles_controller.rb`, views under `app/views/admin/euro/`, `app/services/euro/roles/give.rb`, `app/services/euro/roles/remove.rb`
- Modify: `config/routes.rb` (inside `namespace :admin`, inside the euro constraint), `app/views/admin/_nav.html.erb` (tab `:euro`, only with the switch on), `app/helpers/admin_helper.rb` (`admin_tab`), `app/models/audit_event.rb` (`euro_permission_changed euro_role_given euro_role_removed`), `app/helpers/notifications_helper.rb` (group `euro`, kinds `euro_role_given euro_role_removed`, icon, text, target `eurostaff_root_path`), locales
- Test: `test/controllers/admin/euro/*_test.rb`, `test/services/euro/roles/give_test.rb`

**Interfaces:**
- Consumes: `Euro::Access`, `Euro::Permissions`, `Euro::Role`.
- Produces: routes `admin_euro_root_path` (`GET /admin/euro`), `admin_euro_permissions_path` (`GET`), `admin_euro_permission_path(key)` (`PATCH`, param `on`), `admin_euro_roles_path` (`GET`, `POST`), `admin_euro_role_path(role)` (`DELETE`).
  - `Euro::Roles::Give.call(by:, user:, role:, country: nil, region: nil, parent: nil)` → the `Euro::Role`, or raises `ActiveRecord::RecordInvalid`; audits `euro_role_given`, notifies the user.
  - `Euro::Roles::Remove.call(by:, role:)` → sets `removed_at`, audits, notifies.

- [ ] **Step 1: Failing tests:** non-admin (signed in, a Final TO, and signed out) gets 404 on all four pages; switch off → 404 for the admin too; the permissions page lists the seven keys with their state; `PATCH` flips one, audits `euro_permission_changed` and redirects with a notice; an unknown key is 404; `POST` roles with an account's e-mail or handle creates the role, audits and leaves one notification; a second country TO for the same country re-renders with the error and creates nothing; `DELETE` removes; the three locales render without `translation_missing`; the admin nav shows the Euro tab only with the switch on.
- [ ] **Step 2: Run** `bin/rails test test/controllers/admin/euro test/services/euro`. Expected: FAIL (no route).
- [ ] **Step 3: Implement.** Overview in this phase: the Final's facts, the permissions summary, counts of roles, and the latest 10 `euro_*` audit rows (the waiting list and country table come in Phase 4). Look: the admin area's own (`.admin-page` cards), switches as the Modules page draws them.
- [ ] **Step 4: Run** the same command plus `test/helpers` and `test/i18n_parity_test.rb`. Expected: PASS.
- [ ] **Step 5: Commit** `Admin Euro: permissions and roles`.

### Task 5: Eurostaff shell, Team, and the two menu entries

**Files:**
- Create: `app/controllers/eurostaff/base_controller.rb`, `overview_controller.rb`, `team_controller.rb`, `acting_controller.rb`, `app/views/layouts/eurostaff.html.erb`, `app/views/eurostaff/shared/_sidebar.html.erb`, `_hero.html.erb`, views for overview and team
- Modify: `config/routes.rb`, `app/views/shared/_topbar.html.erb` (viewer's menu: Eurostaff, Admin Euro), locales, `app/assets/tailwind/application.css` (`.eu-*`/`.es-*` rules ported from `zz-euro.css` and the staff mockup's `<style>`)
- Test: `test/controllers/eurostaff/*_test.rb`, `test/controllers/topbar_euro_menu_test.rb`

**Interfaces:**
- Consumes: `Euro::Access`, `Euro::Roles::Give/Remove`.
- Produces: `Eurostaff::BaseController` (`before_action :require_staff` → 404 unless `access.staff?`; helper methods `access`, `championship`; `session[:euro_acting_as]` holds a role id); routes `eurostaff_root_path` (`GET /eurostaff`), `eurostaff_team_path` (`GET`), `eurostaff_team_members_path` (`POST`), `eurostaff_team_member_path(role)` (`DELETE`), `eurostaff_acting_path` (`PATCH`, param `role_id`; blank = highest).

- [ ] **Step 1: Failing tests:** signed out → redirected to sign in; no role → 404; switch off → 404; a regional TO, a country TO, a Final TO and a site admin each get 200 on `/eurostaff` with their own role label in `[data-euro-role]`; Team as Final TO lists everyone and can add a country TO (and cannot with `final_to_manages_roles` off: no form, `POST` 404); Team as country TO lists only their regional TOs and adds one in their own country (not with `country_tos_add_regionals` off; never in another country); a regional TO has no Team link and gets 404 on it; a user with two roles switches with `PATCH /eurostaff/acting` and a role id of someone else is ignored; the viewer's menu shows Eurostaff to staff and admins only, Admin Euro to admins only, neither with the switch off.
- [ ] **Step 2: Run** `bin/rails test test/controllers/eurostaff test/controllers/topbar_euro_menu_test.rb`. Expected: FAIL (no route).
- [ ] **Step 3: Implement.** Layout: site top bar and footer, the blue hero with the logo, the sidebar (sections that exist in this phase: Overview, Public page, Team; the others arrive with their phases), on phones the sidebar through `shared/tabs` `drawer: true`. Overview in this phase: the role, the Final's figures (seats, zeros elsewhere), no waiting list yet.
- [ ] **Step 4: Run** again. Expected: PASS.
- [ ] **Step 5: Commit** `Eurostaff: shell, Team and menu entries`.

### Task 6: Eurostaff → Public page (edit the championship)

**Files:**
- Create: `app/controllers/eurostaff/page_controller.rb`, `app/views/eurostaff/page/edit.html.erb`, `app/javascript/controllers/schedule_rows_controller.js` (add/remove a day and its lines)
- Modify: `config/routes.rb`, `app/models/audit_event.rb` (`euro_page_changed`), locales
- Test: `test/controllers/eurostaff/page_controller_test.rb`

**Interfaces:**
- Consumes: `Euro::Access#can?(:edit_page)`, `#can?(:change_seats)`, `Euro::Championship.current`.
- Produces: `eurostaff_page_path` (`GET` edit, `PATCH` update). Permitted: `name season city country venue address latitude longitude starts_on ends_on how_to_qualify about logo banner`, `photos: []`, `remove_photo_ids: []`, `schedule: [[:day, :title, { lines: [] }]]`, and `seats` only with `:change_seats`.

- [ ] **Step 1: Failing tests:** country TO → 404; Final TO edits and saves text, dates and schedule (audited `euro_page_changed`); with `final_to_edits_page` off the Final TO gets 404 and a site admin still saves; `seats` sent by a Final TO with `final_to_changes_seats` off is ignored and the field is not drawn; a site admin changes it; `ends_on` before `starts_on` re-renders with the error; a 5 MB banner is refused.
- [ ] **Step 2: Run** `bin/rails test test/controllers/eurostaff/page_controller_test.rb`. Expected: FAIL (no route).
- [ ] **Step 3: Implement.** File inputs through `shared/_file_field` with `max_bytes:`.
- [ ] **Step 4: Run** again. Expected: PASS.
- [ ] **Step 5: Commit** `Eurostaff: public page editor`.

### Task 7: Public page, Overview and About

**Files:**
- Create: `app/queries/euro/figures.rb`, `app/helpers/euro_helper.rb`, partials under `app/views/euro/pages/` (`_hero`, `_figures`, `_tabs`, `_overview`, `_about`, `_background`), `app/javascript/controllers/euro_logo_controller.js` (the city letters), `test/system/euro_page_test.rb`
- Modify: `app/views/euro/pages/show.html.erb`, `app/assets/tailwind/application.css`, `config/initializers/content_security_policy.rb` (`policy.frame_src "https://www.openstreetmap.org"`), `app/views/pages/privacy.html.erb` + `privacy.*` locales (OpenStreetMap line), `app/controllers/sitemaps_controller.rb` (`/euro` when on), locales (`euro.*`, `seo.euro.*`)
- Test: `test/queries/euro/figures_test.rb`, `test/controllers/euro/pages_controller_test.rb`, `test/system/euro_page_test.rb`, `test/system/content_security_policy_test.rb` (add `/euro`)

**Interfaces:**
- Consumes: `Euro::Championship.current`.
- Produces: `Euro::Figures.new(championship)` with `#seats`, `#qualified`, `#to_win` (`seats - qualified`), `#events_count`, `#events_to_come` (all but `seats` are 0 in this phase; Phases 2 and 3 fill them without changing the interface); `EuroHelper#euro_map_url(championship)` → the OpenStreetMap embed address for its coordinates, nil without both.

- [ ] **Step 1: Failing tests:** the page shows name, city, dates in the three languages and the seats figure; `?tab=about` shows how to qualify, venue, address and one block per schedule day; no coordinates → no `iframe`; with coordinates the iframe `src` starts with `https://www.openstreetmap.org/export/embed.html`; no photos → no `[data-euro-bg]`; an empty championship (fresh `current`) renders 200 in en/pt/es without empty boxes (Review Focus 5); tabs for later phases (`players`, `metagame`, `organizers`) are not drawn yet; the sitemap lists `/euro` only with the switch on. System: no CSP violation on `/euro` with a map; at 390 px nothing scrolls sideways; with reduced motion the logo does not animate.
- [ ] **Step 2: Run** `bin/rails test test/queries/euro test/controllers/euro` and `bin/rails test:system TEST=test/system/euro_page_test.rb`. Expected: FAIL.
- [ ] **Step 3: Implement,** porting markup and CSS from `public/zz-euro.html` / `zz-euro.css` (hero, animated logo, figures, How to qualify, the Final card with map and schedule, background frames). Tabs are links (`?tab=`), refreshed in place like the other tab rows.
- [ ] **Step 4: Run** the same commands. Expected: PASS.
- [ ] **Step 5: Commit** `Euro: public page, Overview and About`.

### Task 8: Phase 1 close

- [ ] **Step 1: Run** `bin/rails test` and `bin/rails test:system`. Expected: 0 failures, 0 errors.
- [ ] **Step 2: Run** `bin/rubocop` and `bin/brakeman --no-pager`. Expected: no offenses, no warnings.
- [ ] **Step 3: Add** the module's paragraph to `CLAUDE.md` (switch, roles, routes, permission keys, spec link) and commit `Euro phase 1: docs`.
- [ ] **Step 4: Show the owner** locally (port 3002): `/euro`, `/eurostaff` in each role, `/admin/euro`. Stop here: push, PR and staging wait for the owner's word.

---

## Phase 2: Events and their tickets (outline; detailed plan after Phase 1 is reviewed)

| Task | Deliverable | Main files | Interfaces it produces |
|---|---|---|---|
| 2.1 | `euro_events`, `euro_messages` | migration, `Euro::Event`, `Euro::Message` | `Euro::Event::STATES = %w[with_country with_final accepted sent_back declined withdrawn]`; `#holder` (role or `:final`); `state_since`; `Euro::Message` (`subject`, `author`, `role_label`, `kind`, `body`) |
| 2.1b | Pools, shares, the ledger; set pools (Final TO), share (country TO) | `euro_country_pools`, `app/models/euro/ledger.rb`, `Euro::Tickets::{SetPool,SetShare}`, `Eurostaff::TicketsController` | `Euro::Ledger.new(championship)`: `#seats`, `#pooled`, `#free`, `#pool(country)`, `#committed(country)`, `#share(role)`, `#used(role)`, `#room_for?(role, tickets)`; every writer wraps `championship.with_lock`; refusals carry the blocking number |
| 2.2 | The chain (accepting spends tickets: refused when `!room_for?`) | `app/services/euro/events/{submit,send_on,accept,send_back,decline,withdraw,resubmit}.rb` | each `.call(by: access, event:/euro_event:, note:, tickets:)`; raises `Euro::NotAllowed` / `Euro::ReasonRequired`; audits `euro_event_*`; notifies the next holder and the submitter |
| 2.3 | Eurostaff → Events (Final TO, country TO), regional page | `Eurostaff::EventsController`, views, `note_box_controller.js` (button off until 10 characters when required) | `eurostaff_events_path`, member actions per service |
| 2.4 | Waiting lists and sidebar counts | `app/queries/euro/waiting.rb` | `Euro::Waiting.new(access).items` → `[{ kind:, subject:, holder:, since: }]` oldest first; `#count(section)` |
| 2.5 | Public: next events, Organizers tab | `Euro::PagesController`, `app/queries/euro/organizers.rb` | fills `Figures#events_count/#events_to_come` |

Tests that must exist: a regional TO cannot reach `with_final`; a country TO cannot act on another country's event; send back and decline without 10 characters are refused and change nothing; a canceled tournament leaves the circuit; an event cannot be submitted twice; each step leaves exactly one notification for the right person; a declined or withdrawn tournament can be submitted again and a live one cannot; the sum of pools can never pass the seats, of shares the pool, of event tickets the share, under two concurrent requests too; lowering seats, a pool or a share below what is committed is refused with the number; removing a role with open business is refused.

## Phase 3: Winning tickets (outline)

| Task | Deliverable | Main files | Interfaces it produces |
|---|---|---|---|
| 3.4 | Ask for more | `euro_ticket_requests`, `Euro::TicketRequests::{Ask,Give,Forward,Decline}` | reason required on Ask and Decline |
| 3.5 | Give, approve, paid | `euro_tickets`, `Euro::Tickets::{Give,Approve,SendBack,MarkPaid,UndoPaid}`, `Eurostaff::QualifiedController`, `Eurostaff::EventTicketsController` | one ticket per player (unique index + readable error) |
| 3.5b | A qualified player who cannot go: replace or release, up the chain | `euro_ticket_changes`, `Euro::TicketChanges::{Ask,SendOn,SendBack,Accept,Decline}`, Eurostaff views | reason required on Ask, SendBack, Decline; only the event's own TO asks; a replacement comes from that tournament's standings and holds no other ticket; the new ticket is approved and not paid; a release returns one free seat |
| 3.6 | Public: Qualified players, Metagame, by country, latest 10, top 5 commanders | `app/queries/euro/qualified.rb`, `app/queries/euro/metagame.rb` | fills `Figures#qualified/#to_win` |

Tests that must exist (written first): a granted request raises pool, share and event together and never passes the seats; a partial grant; Close the tickets returns the rest to the share; a ticket sent back frees the player for another ticket; a second ticket for one player is refused; more ticks than the event's tickets are refused; only the event's own TO gives; only the Final TO (or site admin) approves and marks paid; paid notifies the organizing TO and the country TO; payment state never appears on a public page or feed.

## Phase 4: News and oversight (outline)

| Task | Deliverable | Main files |
|---|---|---|
| 4.1 | Articles: write, draft, publish, cover | `euro_articles`, `Euro::Article`, `Eurostaff::ArticlesController`, `Euro::ArticlesController#show` (`/euro/news/:slug`) |
| 4.2 | Latest news on Overview; sitemap and SEO for articles | `Euro::PagesController`, `sitemaps_controller` |
| 4.3 | Admin overview in full: waiting everywhere with the holder, eight figures, country by country | `Admin::Euro::OverviewController`, `Euro::Waiting` (site-wide), `app/queries/euro/countries.rb` |
| 4.4 | Activity: the module's audit rows, search and type filter | `Admin::Euro::ActivityController` |

## Self-review notes

- Spec coverage: Goals 1–2 → Phase 1; 3, 5, 6 → Phases 2–3; 4 → Phase 3; 7 → Phases 1–4. Non-goals have no task. The eight points "For the owner to confirm" are built as the spec states them; a different answer changes Phase 2 (points 1, 3, 4) or Phase 3 (2, 5, 8, 9) before its detailed plan is written, and Task 7 (point 7).
- Not covered by any task on purpose: phone designs beyond "one column, drawer, + rows" (no mockup exists), and moving data between seasons.
