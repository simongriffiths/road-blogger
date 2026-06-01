whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

prompt === deploy package specs ===
@db/package_specs/app_config.pks
@db/package_specs/admin_status_api.pks
@db/package_specs/ui_assets_api.pks
@db/package_specs/blog_analytics_api.pks
@db/package_specs/site_search_api.pks
@db/package_specs/sub_api.pks
@db/package_specs/sub_email.pks
@db/package_specs/sub_newsletter.pks
@db/package_specs/sub_gdpr.pks
