whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Deploy public and admin ORDS modules for ROAD Blogger.
-- Approach: Recreate module definitions from module.create.sql files after PL/SQL APIs compile.
-- Reason: Keep HTTP endpoints aligned with the current database package contracts.
-- Expected objects:
--   UI ORDS module
--   SUBSCRIBER ORDS module
--   ANALYTICS ORDS module
--   ADMIN ORDS module
-- Risk: Medium
-- Prior history checked: This stage has previous successful runs and one previous failure in db-history.
-- END INTENT

prompt === deploy ORDS modules ===
@api/modules/ui/module.create.sql
@api/modules/subscriber/module.create.sql
@api/modules/analytics/module.create.sql
@api/modules/admin/module.create.sql
