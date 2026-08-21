whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Tear down the entire ROAD Blogger schema.
-- Approach: Run the drop/ chain in reverse dependency order.
-- Reason: Clean-slate rebuild during development.
-- Expected objects: ALL application objects REMOVED, including every table and all data.
-- Risk: HIGH - DESTRUCTIVE AND IRREVERSIBLE. This permanently deletes SUBSCRIBER EMAIL
--   ADDRESSES AND CONSENT STATE, the suppression list (people who asked never to be
--   contacted again), queued and sent email history, and all analytics. Losing the
--   suppression list is not merely data loss - it risks re-contacting people who
--   unsubscribed. There is no backup step in this script. Dev only, and only when the
--   contents are genuinely disposable. Never test or prod.
-- Prior history checked: Confirm the target environment in db-history AND confirm the
--   connection is the one you think it is before running.
-- END INTENT

-- INTENT:
-- Purpose: Tear down ROAD Blogger database objects in reverse dependency order.
-- Approach: Execute ordered drop-stage scripts manually maintained by precedence class.
-- Reason: Provide a deterministic reset path for development rebuilds and recovery.
-- Expected objects:
--   ORDS modules, package bodies, package specs, views, indexes, tables, sequences, types
-- Risk: High
-- Prior history checked: Previous drop runs were successful in db-history.
-- END INTENT

prompt === ROAD Blogger full teardown ===
@deploy/drop/96_assertions.sql
@deploy/drop/90_rest.sql
@deploy/drop/80_standalone.sql
@deploy/drop/70_package_bodies.sql
@deploy/drop/65_contexts.sql
@deploy/drop/60_package_specs.sql
@deploy/drop/40_views.sql
@deploy/drop/20_indexes.sql
@deploy/drop/10_tables.sql
@deploy/drop/08_sequences.sql
@deploy/drop/05_types.sql
