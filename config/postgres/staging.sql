-- The test site's role and databases (config/deploy.staging.yml), on the real site's Postgres accessory.
-- Run once by hand, as the superuser, after a backup (bin/backup):
--   docker exec -i -e POSTGRES_STAGING_PASSWORD grindin-station-db psql -v ON_ERROR_STOP=1 -U grindin -d postgres \
--     < config/postgres/staging.sql
-- It only adds: the real site's role and databases are not touched, and grindin_staging owns nothing of theirs.

\getenv staging_password POSTGRES_STAGING_PASSWORD
CREATE ROLE grindin_staging LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'staging_password';

CREATE DATABASE grindin_station_staging OWNER grindin_staging;
CREATE DATABASE grindin_station_staging_cache OWNER grindin_staging;
CREATE DATABASE grindin_station_staging_queue OWNER grindin_staging;
CREATE DATABASE grindin_station_staging_cable OWNER grindin_staging;

\connect grindin_station_staging
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS postgis;

\connect grindin_station_staging_cache
CREATE EXTENSION IF NOT EXISTS pgcrypto;

\connect grindin_station_staging_queue
CREATE EXTENSION IF NOT EXISTS pgcrypto;

\connect grindin_station_staging_cable
CREATE EXTENSION IF NOT EXISTS pgcrypto;
