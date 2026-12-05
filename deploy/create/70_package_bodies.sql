whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Compile the ROAD Blogger package bodies.
-- Approach: Invoke each .pkb under db/package_bodies/ in dependency order.
-- Reason: Bodies deploy separately from specs so implementation can be redeployed
--   without changing the public contract.
-- Expected objects: APP_CONFIG, ADMIN_STATUS_API, UI_ASSETS_API, BLOG_ANALYTICS_API,
--   SITE_SEARCH_API, SUB_EMAIL, SUB_API, SUB_NEWSLETTER (bodies)
-- Risk: Low. Review USER_ERRORS after running - a body can fail to compile without
--   failing the script.
-- Prior history checked: Search db-history failures for these package names.
-- END INTENT

-- INTENT:
-- Purpose: Compile ROAD Blogger package bodies.
-- Approach: Execute package bodies in explicit dependency order after package specifications.
-- Reason: Materialise application behaviour for config, analytics, search, subscribers, email, and admin status.
-- Expected objects:
--   APP_CONFIG, ADMIN_STATUS_API, UI_ASSETS_API, BLOG_ANALYTICS_API, SITE_SEARCH_API, SUB_EMAIL, SUB_API, SUB_NEWSLETTER, SUB_GDPR
-- Risk: Medium
-- Prior history checked: Previous package-body stage runs were successful in db-history.
-- END INTENT

prompt === deploy package bodies ===

@db/package_bodies/error_api.pkb
@db/package_bodies/error_api_test.pkb
@db/package_bodies/road_ctx_pkg.pkb
@db/package_bodies/road_ctx_pkg_test.pkb
@db/package_bodies/session_api.pkb
@db/package_bodies/road_admin_api.pkb
@db/package_bodies/road_admin_api_test.pkb

@db/package_bodies/app_config.pkb
@db/package_bodies/admin_status_api.pkb
@db/package_bodies/ui_assets_api.pkb
@db/package_bodies/road_deploy_api.pkb
@db/package_bodies/blog_analytics_api.pkb
@db/package_bodies/site_search_api.pkb
@db/package_bodies/sub_email.pkb
@db/package_bodies/sub_api.pkb
@db/package_bodies/sub_newsletter.pkb
@db/package_bodies/sub_gdpr.pkb
