whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Create the ROAD Blogger application tables.
-- Approach: Invoke the per-table create scripts under db/tables/.
-- Reason: One object per file so a single table can be redeployed in isolation.
-- Expected objects: ROAD_CONFIG, ROAD_PRINCIPALS, ROAD_ROLES, ROAD_PERMISSIONS,
--   ROAD_ROLE_PERMISSIONS, ROAD_PRINCIPAL_ROLES, ERROR_LOG, SUBSCRIBERS, SUPPRESSION_LIST, EMAIL_QUEUE, ANALYTICS_EVENTS,
--   SITE_PAGES, SITE_PAGE_CHUNKS, SITE_SEARCH_IMPORT_RUNS, APP_CONFIG, UI_ASSETS
-- Risk: Low on an empty schema. These tables hold subscriber email addresses and
--   consent state - confirm the target environment before running anywhere but dev.
-- Prior history checked: Search db-history for prior table deploys before rerunning.
-- END INTENT

prompt === deploy tables ===

-- ROAD framework identity and permission tables (build plan phase 2). Ordered so that a table is
-- created before anything referencing it: principals, roles and permissions before the two join
-- tables that point at them.
@db/tables/road_config.create.sql
@db/tables/road_principals.create.sql
@db/tables/road_roles.create.sql
@db/tables/road_permissions.create.sql
@db/tables/road_role_permissions.create.sql
@db/tables/road_principal_roles.create.sql
@db/tables/error_log.create.sql

-- ROAD Blogger application tables
@db/tables/app_config.sql
@db/tables/ui_assets.create.sql
-- One-time upload tokens for the deploy upload route (file-upload spec section 7.4).
@db/tables/road_deploy_tokens.create.sql
@db/tables/analytics_events.sql
@db/tables/site_search_import_runs.sql
@db/tables/site_pages.sql
@db/tables/site_page_chunks.sql
@db/tables/subscribers.sql
@db/tables/suppression_list.sql
@db/tables/rate_limit_log.sql
@db/tables/email_queue.sql
@db/tables/newsletter_sends.sql
@db/tables/send_recipients.sql
@db/tables/link_registry.sql
@db/tables/open_events.sql
@db/tables/click_events.sql
