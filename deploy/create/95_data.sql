whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Seed APP_CONFIG with environment configuration values.
-- Approach: Invoke db/config/app_config.seed.dev.sql.
-- Reason: The application reads runtime behaviour (embedding model, site identity,
--   managed origins) from APP_CONFIG rather than hard-coded constants.
-- Expected objects: APP_CONFIG rows
-- Risk: Medium. This seeds DEV values. Running it against test or prod would overwrite
--   that environment config with dev settings - check the file before running.
-- Prior history checked: Search db-history for prior 95_data runs in this environment.
-- END INTENT

-- INTENT:
-- Purpose: Seed development application configuration after object deployment.
-- Approach: Run the dev APP_CONFIG seed script as the data stage of full deploy.
-- Reason: Ensure deployed APIs have required site, ORDS, analytics, search, and email defaults.
-- Expected objects:
--   APP_CONFIG rows
-- Risk: Medium
-- Prior history checked: Previous data-stage run was successful in db-history.
-- END INTENT

prompt === deploy seed data ===
@db/config/app_config.seed.dev.sql

-- The ROAD identity seed runs AFTER 80_standalone.generated.sql has registered the ORDS JWT
-- profile, because the bootstrap principal is keyed on the issuer read from that profile. 00_full
-- already orders the stages that way; running this file alone against a schema with no JWT profile
-- will refuse rather than seed a principal against a guessed issuer.
@db/config/road_rbac.seed.dev.sql
