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
