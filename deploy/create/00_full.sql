whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Deploy the full ROAD Blogger schema (subscribers, email queue, analytics,
--   semantic site search, UI delivery, admin status).
-- Approach: Run the ordered create/ chain then verify.
-- Reason: Single entry point for a complete schema build.
-- Expected objects:
--   Tables: SUBSCRIBERS, SUPPRESSION_LIST, EMAIL_QUEUE, ANALYTICS_EVENTS, SITE_PAGES,
--     SITE_PAGE_CHUNKS, SITE_SEARCH_IMPORT_RUNS, APP_CONFIG, UI_ASSETS (and others)
--   Sequences, indexes, views, packages, ORDS modules, seed config
-- Risk: Low on an empty schema; Medium on a populated one. Object creates do not drop,
--   so a partial rerun against an existing schema fails rather than silently replacing.
-- Prior history checked: Search db-history for prior 00_full runs in this environment.
-- END INTENT

-- INTENT:
-- Purpose: Run the full ROAD Blogger schema, API, seed data, and verification deployment.
-- Approach: Execute the ordered create-stage scripts rather than relying on dependency inference.
-- Reason: Keep full environment rebuilds deterministic and auditable through one runner entry point.
-- Expected objects:
--   ROAD Blogger tables, indexes, views, packages, ORDS modules, seed config
-- Risk: Medium
-- Prior history checked: This script has multiple previous failed and successful runs in db-history.
-- END INTENT

prompt === ROAD Blogger full deploy ===
@deploy/create/05_types.sql
@deploy/create/08_sequences.sql
@deploy/create/10_tables.sql
@deploy/create/20_indexes.sql
@deploy/create/30_synonyms.sql
@deploy/create/40_views.sql
@deploy/create/60_package_specs.sql
@deploy/create/65_contexts.sql
@deploy/create/70_package_bodies.sql
@deploy/create/75_type_bodies.sql
@deploy/create/80_standalone.generated.sql
@deploy/create/90_rest.sql
@deploy/create/95_data.sql
@deploy/create/96_assertions.sql
@deploy/create/99_verify.sql
