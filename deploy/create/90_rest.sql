whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Define the ORDS modules for public subscribe/unsubscribe, analytics
--   collection, semantic search, UI delivery and protected admin endpoints.
-- Approach: Invoke each module create script plus privileges under api/modules/.
-- Reason: ORDS metadata versioned as code so a rebuild reproduces the API exactly.
-- Expected objects: ORDS modules ui, subscriber, analytics, admin
-- Risk: Medium. Module creates delete and recreate their module, so live public
--   endpoints (subscribe, analytics collection) briefly 404 during the run.
-- Prior history checked: Search db-history for prior 90_rest runs in this environment.
-- END INTENT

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
@api/modules/deploy/module.create.sql
@api/modules/deploy/privileges.create.sql
@api/modules/subscriber/module.create.sql
@api/modules/analytics/module.create.sql
@api/modules/admin/module.create.sql
@api/modules/session/module.create.sql
@api/modules/access/module.create.sql

prompt === deploy ORDS privileges ===
-- Privileges run after the modules they protect. Order matters on a first deploy: a privilege
-- pattern matching a module that does not yet exist protects nothing, and the endpoint would be
-- briefly reachable without a token.
@api/modules/admin/privileges.create.sql
@api/modules/session/privileges.create.sql
@api/modules/access/privileges.create.sql
