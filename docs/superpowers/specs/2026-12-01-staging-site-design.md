# Staging site (staging.grindin.cedhpt.com): short design

Date: 2026-12-01. Owner's decisions are marked **(owner)**; the rest are my calls and can be changed.

## Why

More people are joining the project (two collaborators with write access on GitHub: `Mulokai`, `fbatista`) and
will test Grindin Station. The real site already has a real event with invitations going out, so new work needs a
place to be tried live before players see it.

## Goals

- A second copy of the site at `https://staging.grindin.cedhpt.com`, on the same VPS, at no extra cost.
- **Staging first (owner)**: every change lands on staging; it goes to the real site only after the owner's OK.
- Hidden: an entry password **(owner)**, no links from the real site, search engines told to stay away.
- Fictional data that the testers build up themselves **(owner)**; never a copy of the real players.

## Non-goals

- No second server, no load testing on staging (one CPU is shared with the real site).
- No Google/Discord sign-in on staging at the start (needs the owner to add the address in each console).
- No change to what the real site shows or to its data.

## Anti-goals

- Staging must never be able to read or write the real database, send e-mail to real people, or be mistaken
  for the real site.
- A collaborator's merge must never reach the real site without the owner's OK.

## Approaches considered

1. **Second Kamal service on the same VPS, same Postgres server, separate role and databases** (chosen). Cheapest
   and closest to production. Cost: staging shares CPU and memory with the real site, so its container gets a
   memory limit.
2. A separate VPS. Full isolation, but a monthly cost and a second machine to harden and back up. Not needed for
   a handful of testers.
3. A `staging` Rails environment. Rejected: staging should run exactly the production settings; a few switches
   read from ENV are enough.

## Design

- **Service**: `config/deploy.staging.yml`, service `grindin-station-staging`, same image, own storage volume,
  no accessory of its own, memory limit, proxy host `staging.grindin.cedhpt.com` (Let's Encrypt).
- **Database**: role `grindin_staging` (no superuser, own password) owning four `grindin_station_staging*`
  databases on the existing Postgres accessory; created once by hand from `config/postgres/staging.sql`, after a
  backup. `grindin_app` and the production databases are not touched; `grindin_staging` gets no rights on them.
- **Switch**: `GS_STAGING=1` in the staging container, and nothing else differs from production:
  - `Features` reads a `staging` set in `config/features.yml` (every module on);
  - a "TEST SITE" strip in every layout; `X-Robots-Tag: noindex, nofollow` and a disallow-all `robots.txt`;
  - no SMTP secrets are given to staging, so no mail leaves; a public sign-up is confirmed at once;
  - HTTP Basic entry password from `STAGING_PASSWORD` (one shared name and password for the testers), `/up`
    exempt; refused to boot on staging without it;
  - no sample data: the seeds do nothing on staging (it starts empty; the testers build their own data). Changed
    after the first deploy, where `db:prepare` seeded the fresh database and failed on test-only files.
- **Flow**:
  - CI green on `main` → automatic deploy to **staging** (today this deploys the real site);
  - the real site deploys only when the `production` branch is moved forward to a commit already on `main` and
    green; the GitHub `production` environment requires the owner's approval, so nobody else can publish;
  - Claude moves `production` only on the owner's word, as with merges today.
- **GitHub**: new environment `staging` with its own secrets (`GS_VPS_HOST`, `GS_DOMAIN`, `SSH_KNOWN_HOSTS`,
  `SECRET_KEY_BASE`, `POSTGRES_STAGING_PASSWORD`, `SSH_PRIVATE_KEY` of a new key used only by staging,
  `STAGING_PASSWORD`). No `RAILS_MASTER_KEY`: the app does not use credentials.

As built (plan `docs/superpowers/plans/2026-12-01-staging-site.md`): the real site deploys on a push to the
`production` branch (`deploy.yml`), after checking the commit is on `main` with the five checks green
(`bin/production-gate`), instead of an approval click; the staging deploy is its own workflow
(`deploy-staging.yml`). Workflows started by `workflow_run` always run on `main`, so an environment branch rule
could not tell staging and production apart that way.

## Owner's steps

1. DNS: `A` record `staging.grindin` → `2.25.23.72`.
2. Secrets that only the owner can supply for the `staging` environment (values never pass through the chat).
3. OK to add the staging role and databases on the Postgres server (backup first).

## Left to the builder

File names of the banner partial, the exact wording (en/pt/es), the memory limit value, test layout.
