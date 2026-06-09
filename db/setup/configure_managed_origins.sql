whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Configure managed public origins for ROAD Blogger.
-- Approach: Store the approved ORDS and site host allow-list in APP_CONFIG.
-- Reason: Analytics and public endpoints need explicit origin policy across production and test hosts.
-- Expected objects:
--   APP_CONFIG row ALLOWED_ORIGINS
-- Risk: Medium
-- Prior history checked: Previous configure-managed-origins run was successful in db-history.
-- END INTENT

prompt === configure managed origins ===

begin
  app_config_api.set_value(
    'ALLOWED_ORIGINS',
    '["https://GEB0D0F36A9A4B0-QUORATEDB.adb.uk-cardiff-1.oraclecloudapps.com","https://elvirasjournal.io","https://simongriffiths.io","https://test.simongriffiths.io"]'
  );

  commit;
end;
/

prompt === managed origins configured ===
