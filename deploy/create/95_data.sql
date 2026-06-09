whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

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
