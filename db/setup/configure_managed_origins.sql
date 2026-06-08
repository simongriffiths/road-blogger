whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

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
