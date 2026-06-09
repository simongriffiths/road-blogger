whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Create the ROAD Blogger Free ADB development schema and ORDS URL mapping.
-- Approach: Run from the admin connection, refuse existing schema/alias conflicts, then create user grants and ORDS enablement.
-- Reason: Bootstrap a clean application schema for normal run-sql.sh deployments through road_blogger_free_dev.
-- Expected objects:
--   ROAD_BLOGGER_FREE_DEV user
--   roadblogdev ORDS alias
-- Risk: High
-- Prior history checked: Admin bootstrap is outside normal run-sql.sh history; related deployment history was reviewed in db-history.
-- END INTENT

set define on
set verify on
set serveroutput on size unlimited
set linesize 200

prompt === ROAD Blogger Free Dev Schema Create ===
prompt Run only from the road_blogger_free_admin connection after reviewing free-dev-preflight.sql output.
prompt This script creates one new schema and enables ORDS only for that schema.
prompt It fails if the schema or ORDS alias already exists.

define schema_name = 'ROAD_BLOGGER_FREE_DEV'
define ords_alias  = 'roadblogdev'

accept schema_password char prompt 'Password for ROAD_BLOGGER_FREE_DEV: ' hide

declare
  l_count number;
begin
  select count(*)
  into   l_count
  from   dba_users
  where  username = upper('&schema_name');

  if l_count > 0 then
    raise_application_error(
      -20001,
      'Schema &schema_name already exists. Refusing to alter an existing user.'
    );
  end if;

  select count(*)
  into   l_count
  from   ords_metadata.dba_ords_schemas
  where  lower(pattern) = lower('&ords_alias')
  and    parsing_schema <> upper('&schema_name');

  if l_count > 0 then
    raise_application_error(
      -20002,
      'ORDS alias &ords_alias is already used by another schema. Choose a different alias.'
    );
  end if;
end;
/

create user &schema_name identified by "&schema_password"
  default tablespace data
  temporary tablespace temp
  quota unlimited on data;

grant create session to &schema_name;
grant create table to &schema_name;
grant create view to &schema_name;
grant create sequence to &schema_name;
grant create procedure to &schema_name;
grant create trigger to &schema_name;
grant create type to &schema_name;
grant create job to &schema_name;
grant execute on sys.dbms_crypto to &schema_name;

begin
  ords.enable_schema(
    p_enabled             => true,
    p_schema              => upper('&schema_name'),
    p_url_mapping_type    => 'BASE_PATH',
    p_url_mapping_pattern => lower('&ords_alias'),
    p_auto_rest_auth      => false
  );
  commit;
end;
/

prompt
prompt === created schema ===
select username,
       account_status,
       default_tablespace
from   dba_users
where  username = upper('&schema_name');

prompt
prompt === ORDS mapping ===
select parsing_schema as schema,
       type as url_mapping_type,
       pattern as url_mapping_pattern,
       auto_rest_auth,
       status as enabled
from   ords_metadata.dba_ords_schemas
where  parsing_schema = upper('&schema_name');

prompt
prompt === next step ===
prompt Create a SQLcl saved connection named road_blogger_free_dev for this schema.
