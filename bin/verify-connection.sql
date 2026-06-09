-- INTENT:
-- Purpose: Verify SQLcl saved-connection access to the selected ROAD Blogger environment.
-- Approach: Run a minimal SELECT from DUAL through bin/run-sql.sh.
-- Reason: Confirm wallet, SQLcl, saved connection, and schema access before larger database work.
-- Expected objects:
--   DUAL
-- Risk: Low
-- Prior history checked: Previous verify-connection runs were successful in db-history.
-- END INTENT

select 'connected' as status from dual;
