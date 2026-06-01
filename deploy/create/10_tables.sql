whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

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
