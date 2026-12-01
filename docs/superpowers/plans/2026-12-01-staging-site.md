# Staging site Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A second, password-protected copy of Grindin Station at `https://staging.grindin.cedhpt.com` on the same VPS; green merges to `main` deploy there, the real site deploys only from a `production` branch the owner controls.

**Architecture:** One ENV switch (`GS_STAGING=1`) turns on a Rack gate (HTTP Basic, noindex, disallow-all robots), a "TEST SITE" strip, every module and instant sign-up confirmation. A standalone Kamal config (`config/deploy.staging.yml`, own secrets file, no accessories) runs service `grindin-station-staging` against a separate role and four databases on the existing Postgres. Two workflows: staging after green CI on `main`; production on a push to `production`, refused unless the commit is on `main` with the five checks green.

**Tech Stack:** Rails 8.1, Rack middleware, Kamal 2.12 (`-c` config file, `secrets_path`), GitHub Actions environments and a branch ruleset, Postgres 17 (postgis accessory).

**Spec:** `docs/superpowers/specs/2026-12-01-staging-site-design.md`

## Global Constraints

- Real site (`grindin.cedhpt.com`) behaves exactly as today: with `GS_STAGING` unset every new code path is inert.
- Staging never gets SMTP, Google/Discord, JARVIS or the production database credentials; role `grindin_staging` gets no rights on `grindin_station_production*`.
- Staging needs no `RAILS_MASTER_KEY` (credentials are unused); it gets its own `SECRET_KEY_BASE`.
- Secret values never appear in chat, logs or commits; generated values go straight from `openssl rand -hex 32` to `gh secret set` / the server over stdin.
- Entry password: `STAGING_PASSWORD`, set by the owner in GitHub; user name fixed `grindin`. Boot refuses `GS_STAGING=1` with a password shorter than 12 characters.
- `/up` is never behind the gate (kamal-proxy health check).
- Copy: strip text en "TEST SITE · fictional data · not the real Grindin Station", pt "SITE DE TESTE · dados fictícios · não é o Grindin Station real", es "SITIO DE PRUEBA · datos ficticios · no es el Grindin Station real".
- Merge only with the five checks green; no admin merge, no force push to `main`.

## Review Focus

1. Asset, Active Storage and `/api/v1` requests on staging without the password → 401 (gate is Rack-level, not a controller filter). Test in Task 1.
2. A wrong password with the right length → 401 (constant-time compare, no early accept). Test in Task 1.
3. `GS_STAGING` set to anything other than `"1"` (e.g. `"0"`, `"false"`) → staging off. Test in Task 1.
4. A push to `production` of a commit not on `main`, or with a red/missing check → production job fails before Kamal runs. Verified in Task 3 by reading the script against a fake check list (`bin/production-gate` unit test).
5. Sign-up on the real site still sends the confirmation e-mail and starts no session. Test in Task 2.

---

### Task 1: The staging switch and the entry gate

**Files:**
- Create: `app/models/staging.rb`, `lib/staging/gate.rb`, `config/initializers/staging.rb`
- Modify: `app/models/features.rb` (read set), `config/features.yml` (add `staging:` block, every module `true`), `db/seeds.rb:3`
- Test: `test/models/staging_test.rb`, `test/integration/staging_gate_test.rb`

**Interfaces:**
- Produces: `Staging.on? -> Boolean` (`ENV["GS_STAGING"] == "1"`), `Staging::USER = "grindin"`, `Staging.password -> String` (`ENV["STAGING_PASSWORD"].to_s`), `Staging::Gate.new(app)` Rack middleware.

- [ ] **Step 1: Write the failing tests**
  - `staging_test.rb`: `on?` true only for `"1"`; false for nil, `"0"`, `"false"` (use `ClimateControl`-style `with_env` helper in the test: set/restore `ENV` manually).
  - `staging_gate_test.rb` builds `Staging::Gate.new(->(_env) { [200, {}, ["ok"]] })` and drives it with `Rack::MockRequest`, `ENV["GS_STAGING"]="1"`, `ENV["STAGING_PASSWORD"]="correct-horse-staple"`:
    - `GET /` no auth → 401, header `www-authenticate` = `Basic realm="Grindin Station staging"`, `x-robots-tag` = `noindex, nofollow`.
    - `GET /assets/application.css`, `/rails/active_storage/blobs/x`, `/api/v1/events/x/info` no auth → 401.
    - `GET /` with `grindin:correct-horse-staple` → 200 and `x-robots-tag` = `noindex, nofollow`.
    - wrong password of equal length and wrong user → 401.
    - `GET /up` no auth → 200; `GET /robots.txt` no auth → 200, body `"User-agent: *\nDisallow: /\n"`.
    - with `GS_STAGING` unset → `GET /` 200 with no `x-robots-tag`.
  - `Features` test: with `GS_STAGING=1` and `Features.settings = nil`, `Features.on?(:organizers)` is true (restore `settings` after).

- [ ] **Step 2: Run them, expect failures** — `bin/rails test test/models/staging_test.rb test/integration/staging_gate_test.rb` → NameError `Staging`.

- [ ] **Step 3: Implement**
  - `Staging::Gate#call(env)`: pass through untouched when `!Staging.on?`; `/up` passes; `/robots.txt` answers the disallow-all text; otherwise `Rack::Auth::Basic::Request`, compare user and password with `ActiveSupport::SecurityUtils.secure_compare`; add `x-robots-tag` to every staging response.
  - `config/initializers/staging.rb`: `require "staging/gate"`; `Rails.application.config.middleware.insert_before 0, Staging::Gate`; `raise "GS_STAGING=1 needs STAGING_PASSWORD (12+ characters)" if Staging.on? && Staging.password.length < 12`.
  - `Features.settings` reads `"staging"` when `Staging.on?`, else `Rails.env`.
  - `db/seeds.rb`: abort only when `Rails.env.production? && !Staging.on?`.

- [ ] **Step 4: Run tests, expect pass**; also `bin/rails test test/integration/launch_phase_test.rb`.

- [ ] **Step 5: Commit** `Staging switch: entry password, noindex, every module on`.

### Task 2: Test-site strip and instant confirmation

**Files:**
- Create: `app/views/shared/_staging_strip.html.erb`
- Modify: layouts `application`, `play`, `public`, `screen`, `print`, `timer` (first element inside the body, `<%= render "shared/staging_strip" if Staging.on? %>`); `config/locales/{en,pt,es}.yml` (`staging.strip`, copy from Global Constraints); `app/controllers/registrations_controller.rb`
- Test: `test/controllers/registrations_controller_test.rb`, `test/integration/staging_strip_test.rb`

**Interfaces:** Consumes `Staging.on?` (Task 1).

- [ ] **Step 1: Failing tests**
  - Strip: with `GS_STAGING=1` (gate credentials in the request headers), `GET /` contains `[data-staging-strip]` with the en text; without the switch the element is absent.
  - Sign-up on staging: POST `/registrations` → user `confirmed?`, a session exists (redirect to the signed-in landing), `assert_no_enqueued_emails`.
  - Sign-up off staging (existing behaviour kept): unconfirmed, one confirmation mail enqueued, no session.
- [ ] **Step 2: Run, expect failures.**
- [ ] **Step 3: Implement** — strip: one line, `role="status"`, small caps, monochrome (border `border-line`, `text-ink`), not sticky. Registrations: when `Staging.on?` build with `needs_confirmation: false`, `start_new_session_for @user`, redirect where the confirmation link would send, no mail.
- [ ] **Step 4: Run tests + `test/i18n_parity_test.rb`, expect pass.**
- [ ] **Step 5: Commit** `Staging: test-site strip and sign-up without e-mail`.

### Task 3: Deploy files

**Files:**
- Create: `config/deploy.staging.yml`, `.kamal/secrets.staging`, `config/postgres/staging.sql`, `.github/workflows/deploy-staging.yml`, `bin/production-gate`
- Modify: `.github/workflows/deploy.yml`, `CLAUDE.md` (Deployment section), the spec (approaches as built)
- Test: `test/lib/production_gate_test.rb`

**Interfaces:** `bin/production-gate SHA` (Ruby, reads `gh api repos/$GITHUB_REPOSITORY/commits/SHA/check-runs` JSON on stdin) exits 0 only when `lint scan_ruby scan_js test docker` each have a completed run with conclusion `success`; prints the missing/failed names otherwise.

- [ ] **Step 1: Failing test** for `production-gate` (all five green → 0; one `failure` → 1 naming it; one missing → 1).
- [ ] **Step 2: Implement** `bin/production-gate`; run the test.
- [ ] **Step 3: `config/deploy.staging.yml`** (standalone, ERB like `deploy.yml`): `service: grindin-station-staging`, same `image`/`registry`/`builder`/`asset_path`, `secrets_path: .kamal/secrets.staging`, `servers.web.hosts: [vps_host]` with `options: { memory: 768m }`, proxy host `ENV.fetch("GS_DOMAIN", "staging.grindin.example.com")` with the same buffering/healthcheck, `volumes: ["grindin_staging_storage:/rails/storage"]`, env secret `SECRET_KEY_BASE`, four `*_DATABASE_URL`, `STAGING_PASSWORD`; clear `SOLID_QUEUE_IN_PUMA: true`, `RAILS_LOG_LEVEL: info`, `GS_DOMAIN`, `GS_STAGING: "1"`; no `accessories`.
- [ ] **Step 4: `.kamal/secrets.staging`**: `KAMAL_REGISTRY_PASSWORD`, `SECRET_KEY_BASE`, `STAGING_PASSWORD`, `POSTGRES_STAGING_PASSWORD`, URLs `postgis://grindin_staging:$POSTGRES_STAGING_PASSWORD@grindin-station-db:5432/grindin_station_staging[_cache|_queue|_cable]`, all from ENV. Note: Kamal also reads `.kamal/secrets.staging-common`; none exists.
- [ ] **Step 5: `config/postgres/staging.sql`**: same shape as `init.sql`: `\getenv staging_password POSTGRES_STAGING_PASSWORD`, role `grindin_staging LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE`, four databases owned by it, `pgcrypto` everywhere, `postgis` on the primary. Nothing in it touches the production role or databases. Task 4 proves the separation: connected as `grindin_staging` to `grindin_station_production`, `SELECT count(*) FROM users` → permission denied.
- [ ] **Step 6: Workflows**
  - `deploy-staging.yml`: `workflow_run` of CI, `branches: [main]`, success + push only; jobs preflight + deploy in environment `staging` (required: `GS_VPS_HOST GS_DOMAIN SECRET_KEY_BASE POSTGRES_STAGING_PASSWORD STAGING_PASSWORD SSH_PRIVATE_KEY SSH_KNOWN_HOSTS`, missing → skip with a warning, as today); steps as in `deploy.yml`; run `bin/kamal deploy -c config/deploy.staging.yml`; `concurrency: group: deploy`.
  - `deploy.yml`: triggers become `push: branches: [production]` and `workflow_dispatch` (unchanged inputs); new first step in deploy: `git fetch origin main` + `git merge-base --is-ancestor $GITHUB_SHA origin/main`, then `gh api …/check-runs --paginate | bin/production-gate $GITHUB_SHA` (permissions add `checks: read`); checkout with `fetch-depth: 0`.
- [ ] **Step 7: Verify config parses** — `GS_VPS_HOST=203.0.113.10 GS_DOMAIN=staging.grindin.example.com bin/kamal config -c config/deploy.staging.yml` with dummy ENV for the secrets → prints service `grindin-station-staging`, no accessories; `bin/kamal config` (production) unchanged. `actionlint` if installed.
- [ ] **Step 8: Docs + commit** `Deploy: staging after green main, real site from the production branch`. Full `bin/rails test`, `bin/rubocop`, `bin/brakeman --no-pager`, then open the PR.

### Task 4: Owner-gated setup (outside the repo; each line needs the owner's OK in chat)

- [ ] DNS (owner): `A staging.grindin → 2.25.23.72`; check `dig +short staging.grindin.cedhpt.com`.
- [ ] Server: `bin/backup`, then one script on the Mac generates `POSTGRES_STAGING_PASSWORD`, runs `staging.sql` inside `grindin-station-db` over SSH (value on stdin, never printed) and stores it with `gh secret set --env staging`; check `\l` lists four `grindin_station_staging*` owned by `grindin_staging` and production ownership unchanged.
- [ ] GitHub: environment `staging` (deployment branch `main`); secrets `GS_VPS_HOST`, `GS_DOMAIN`, `SSH_KNOWN_HOSTS` (public values), `SECRET_KEY_BASE` (generated, piped), `SSH_PRIVATE_KEY` (a new key just for staging, public half added to the server; private half piped, never printed); `STAGING_PASSWORD` set by the owner.
- [ ] GitHub: `production` environment deployment branch → `production` only; ruleset on `refs/heads/production`: no deletion, no force push, updates restricted, bypass = repository admin.
- [ ] Merge the PR (five green) → watch staging deploy → open `https://staging.grindin.cedhpt.com`: 401 without password, strip visible after, `/up` 200; real site unchanged.
- [ ] On the owner's word: push `production` at the same commit → production job passes the gate → live checks on the real site.
