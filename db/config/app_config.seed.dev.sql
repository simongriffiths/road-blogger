-- INTENT:
-- Purpose: Seed ROAD Blogger development application configuration.
-- Approach: Set required APP_CONFIG values for site identity, ORDS endpoints, analytics, search, and email defaults.
-- Reason: Local/dev deployments need deterministic configuration after schema rebuilds.
-- Expected objects:
--   APP_CONFIG rows
-- Risk: Medium
-- Prior history checked: Data-stage deployment history was reviewed in db-history.
-- END INTENT

begin
  app_config_api.set_value('SITE_CODE', 'roadblogdev');
  app_config_api.set_value('SITE_NAME', 'Blogul Elvirei');
  app_config_api.set_value('PUBLIC_BASE_URL', 'https://elvirasjournal.io');
  app_config_api.set_value('ORDS_PUBLIC_BASE_URL', 'https://GEB0D0F36A9A4B0-QUORATEDB.adb.uk-cardiff-1.oraclecloudapps.com');
  app_config_api.set_value('ORDS_SITE_ALIAS', 'roadblogdev');
  app_config_api.set_value('ALLOWED_ORIGINS', '["https://GEB0D0F36A9A4B0-QUORATEDB.adb.uk-cardiff-1.oraclecloudapps.com","https://elvirasjournal.io","https://simongriffiths.io","https://test.simongriffiths.io"]');
  app_config_api.set_value('SUBSCRIBE_ENDPOINT', '/subscribe');
  app_config_api.set_value('CONFIRM_ENDPOINT', '/confirm');
  app_config_api.set_value('UNSUBSCRIBE_ENDPOINT', '/unsubscribe');
  app_config_api.set_value('ANALYTICS_ENDPOINT', '/analytics/pageview');
  app_config_api.set_value('SEARCH_ENDPOINT', '/search');
  app_config_api.set_value('ADMIN_BASE_URL', 'https://GEB0D0F36A9A4B0-QUORATEDB.adb.uk-cardiff-1.oraclecloudapps.com/ords/roadblogdev/ui/blog_admin');
  app_config_api.set_value('EMAIL_FROM', '');
  app_config_api.set_value('EMAIL_REPLY_TO', '');
  app_config_api.set_value('EMAIL_FROM_NAME', 'Blogul Elvirei');
  app_config_api.set_value('SMTP_HOST', '');
  app_config_api.set_value('SMTP_PORT', '587');
  app_config_api.set_value('SMTP_CREDENTIAL_NAME', 'OCI_SMTP');
  app_config_api.set_value('EMBEDDING_PROVIDER', 'database');
  app_config_api.set_value('EMBEDDING_MODEL', 'ALL_MINILM_L12_V2');
  app_config_api.set_value('EMBEDDING_DIMENSIONS', '384');
  app_config_api.set_value('EMBEDDING_DISTANCE', 'COSINE');
  app_config_api.set_value('EMBEDDING_CREDENTIAL', '');
  app_config_api.set_value('SEARCH_MAX_RESULTS', '20');
  app_config_api.set_value('ANALYTICS_ENABLED', 'Y');
  app_config_api.set_value('SEARCH_ENABLED', 'Y');
end;
/
