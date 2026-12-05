whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Compile ROAD Blogger package specifications.
-- Approach: Execute package specs in explicit dependency order before package bodies.
-- Reason: Ensure public PL/SQL contracts are valid before body compilation and API deployment.
-- Expected objects:
--   APP_CONFIG, ADMIN_STATUS_API, UI_ASSETS_API, BLOG_ANALYTICS_API, SITE_SEARCH_API, SUB_API, SUB_EMAIL, SUB_NEWSLETTER, SUB_GDPR
-- Risk: Medium
-- Prior history checked: Previous package-spec stage runs were successful in db-history.
-- END INTENT

prompt === deploy package specs ===

-- ROAD framework packages first: road_ctx_pkg is the trusted setter named in the USING clause of
-- the application context created by 65_contexts.sql, so its spec must exist before that stage.
@db/package_specs/error_api.pks
@db/package_specs/error_api_test.pks
@db/package_specs/road_ctx_pkg.pks
@db/package_specs/road_ctx_pkg_test.pks
@db/package_specs/session_api.pks
@db/package_specs/road_admin_api.pks
@db/package_specs/road_admin_api_test.pks

@db/package_specs/app_config.pks
@db/package_specs/admin_status_api.pks
@db/package_specs/ui_assets_api.pks
@db/package_specs/road_deploy_api.pks
@db/package_specs/blog_analytics_api.pks
@db/package_specs/site_search_api.pks
@db/package_specs/sub_api.pks
@db/package_specs/sub_email.pks
@db/package_specs/sub_newsletter.pks
@db/package_specs/sub_gdpr.pks
