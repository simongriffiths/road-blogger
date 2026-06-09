-- ============================================================
-- OCI Email Delivery Application Configuration
-- Run as the ROAD Blogger application schema, not ADMIN.
--
-- This script:
--   1. Creates/replaces the schema-owned OCI_SMTP credential.
--   2. Stores non-secret email settings in APP_CONFIG.
--
-- Values are loaded from:
--   /Users/Simon/config/road_blogger_email_setup.sql
--
-- Keep that file outside source control.
-- ============================================================

-- INTENT:
-- Purpose: Configure schema-owned OCI Email Delivery settings for ROAD Blogger.
-- Approach: Source local SQLcl definitions, recreate the SMTP credential, and persist non-secret email config.
-- Reason: Transactional confirmation email needs a schema-local credential and APP_CONFIG values.
-- Expected objects:
--   OCI_SMTP credential
--   APP_CONFIG email delivery rows
-- Risk: High
-- Prior history checked: Email queue and SUB_EMAIL runs in db-history show this area has needed follow-up diagnostics.
-- END INTENT

set verify off
set define ^

@/Users/Simon/config/road_blogger_email_setup.sql

begin
  begin
    dbms_cloud.drop_credential(q'~^road_blogger_smtp_credential_name~');
  exception
    when others then
      null;
  end;

  dbms_cloud.create_credential(
    credential_name => q'~^road_blogger_smtp_credential_name~',
    username        => q'~^road_blogger_smtp_username~',
    password        => q'~^road_blogger_smtp_password~'
  );

  app_config_api.set_value('SMTP_HOST', q'~^road_blogger_smtp_host~');
  app_config_api.set_value('SMTP_PORT', q'~^road_blogger_smtp_port~');
  app_config_api.set_value('SMTP_CREDENTIAL_NAME', q'~^road_blogger_smtp_credential_name~');
  app_config_api.set_value('EMAIL_FROM', q'~^road_blogger_email_from~');
  app_config_api.set_value('EMAIL_REPLY_TO', q'~^road_blogger_email_reply_to~');
  app_config_api.set_value('EMAIL_FROM_NAME', q'~^road_blogger_email_from_name~');

  commit;
  dbms_output.put_line('Email Delivery configuration saved for this schema.');
end;
/

column config_key format a24
column config_value format a90

select config_key,
       case
         when config_key like '%PASSWORD%' then '***'
         else dbms_lob.substr(config_value, 4000, 1)
       end as config_value
  from app_config
 where config_key in (
       'SMTP_HOST',
       'SMTP_PORT',
       'SMTP_CREDENTIAL_NAME',
       'EMAIL_FROM',
       'EMAIL_REPLY_TO',
       'EMAIL_FROM_NAME'
 )
 order by config_key;

set define &
