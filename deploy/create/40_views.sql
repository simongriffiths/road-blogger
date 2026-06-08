whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

prompt === deploy views ===
@db/views/v_active_subscribers.create.sql
@db/views/v_send_summary.create.sql
@db/views/v_subscriber_growth.create.sql
@db/views/v_email_queue_summary.create.sql
@db/views/v_analytics_daily_views.create.sql
@db/views/v_analytics_top_pages.create.sql
@db/views/v_analytics_source_pages.create.sql
@db/views/v_analytics_sessions.create.sql
@db/views/v_analytics_referrers.create.sql
@db/views/v_analytics_countries.create.sql
@db/views/v_search_index_status.create.sql
