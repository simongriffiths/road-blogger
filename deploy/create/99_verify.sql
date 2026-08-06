whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Confirm a completed deployment is healthy.
-- Approach: Read-only probes across the deployed objects.
-- Reason: A deploy that compiled cleanly can still be misconfigured; this surfaces that
--   in the run log.
-- Expected objects: None created. Read-only.
-- Risk: None. No DML, no DDL.
-- Prior history checked: Not applicable - read-only verification.
-- END INTENT

-- INTENT:
-- Purpose: Verify that a ROAD Blogger deployment produced expected core objects.
-- Approach: Query subscriber count and key package object statuses after deploy stages complete.
-- Reason: Provide a low-cost SQL verification point before contract and endpoint tests.
-- Expected objects:
--   SUB_API
--   SUB_EMAIL
--   SUB_NEWSLETTER
--   SUB_GDPR
--   SITE_SEARCH_API
--   ADMIN_STATUS_API
-- Risk: Low
-- Prior history checked: Previous verify-stage runs were successful in db-history.
-- END INTENT

prompt === verify ROAD Blogger deployment ===
select count(*) as subscriber_count from subscribers;
select object_name, status
  from user_objects
 where object_name in ('SUB_API', 'SUB_EMAIL', 'SUB_NEWSLETTER', 'SUB_GDPR', 'SITE_SEARCH_API', 'ADMIN_STATUS_API')
 order by object_name;
