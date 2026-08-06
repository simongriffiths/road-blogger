whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Create the ROAD Blogger application tables.
-- Approach: Invoke the per-table create scripts under db/tables/.
-- Reason: One object per file so a single table can be redeployed in isolation.
-- Expected objects: SUBSCRIBERS, SUPPRESSION_LIST, EMAIL_QUEUE, ANALYTICS_EVENTS,
--   SITE_PAGES, SITE_PAGE_CHUNKS, SITE_SEARCH_IMPORT_RUNS, APP_CONFIG, UI_ASSETS
-- Risk: Low on an empty schema. These tables hold subscriber email addresses and
--   consent state - confirm the target environment before running anywhere but dev.
-- Prior history checked: Search db-history for prior table deploys before rerunning.
-- END INTENT

prompt === deploy tables ===
@db/tables/app_config.sql
@db/tables/ui_assets.create.sql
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
