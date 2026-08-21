whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Install the ROAD identity model into an EXISTING ROAD Blogger schema -- the six
--   framework tables plus ERROR_LOG.
-- Approach: Run the per-table create scripts from db/tables/ in dependency order. No DDL is
--   written here: db/tables/ holds the single definition of every table, and a second copy would
--   drift from the first without anyone noticing until a rebuild disagreed with a running schema.
-- Reason: build-plan-01-auth0-adoption.md phase 2. deploy/create/10_tables.sql is create-only and
--   fails with ORA-00955 against a populated schema (observed: run 20260821_144740), so a full
--   deploy is not available here. 00_full.sql now includes these tables for a rebuild from empty;
--   this script is the path for the schema that already exists.
-- Expected objects:
--   ROAD_CONFIG, ROAD_PRINCIPALS, ROAD_ROLES, ROAD_PERMISSIONS, ROAD_ROLE_PERMISSIONS,
--   ROAD_PRINCIPAL_ROLES, ERROR_LOG
-- Risk: Low. Creates only; touches no existing table and no subscriber data. NOT idempotent, in
--   keeping with every other create script in this repository -- a second run fails on ORA-00955
--   rather than altering anything. The verification block at the end is the re-runnable part.
-- Prior history checked: 20260821_144740 deploy/create/10_tables.sql FAILED with ORA-00955 on
--   app_config, which is what this script exists to route around. No prior identity work exists.
-- END INTENT

set serveroutput on size unlimited

prompt === install ROAD identity tables ===

-- Order matters: a table must exist before the table that references it. road_role_permissions and
-- road_principal_roles carry the foreign keys, so they come last.
@db/tables/road_config.create.sql
@db/tables/road_principals.create.sql
@db/tables/road_roles.create.sql
@db/tables/road_permissions.create.sql
@db/tables/road_role_permissions.create.sql
@db/tables/road_principal_roles.create.sql
@db/tables/error_log.create.sql

prompt === verification ===

declare
  type t_tables is table of varchar2(30);
  l_expected t_tables := t_tables(
    'ROAD_CONFIG', 'ROAD_PRINCIPALS', 'ROAD_ROLES', 'ROAD_PERMISSIONS',
    'ROAD_ROLE_PERMISSIONS', 'ROAD_PRINCIPAL_ROLES', 'ERROR_LOG'
  );
  l_found   number;
  l_missing number := 0;
begin
  for i in 1 .. l_expected.count loop
    select count(*) into l_found from user_tables where table_name = l_expected(i);
    if l_found = 0 then
      dbms_output.put_line('[FAIL] missing: ' || l_expected(i));
      l_missing := l_missing + 1;
    else
      dbms_output.put_line('[OK  ] ' || l_expected(i));
    end if;
  end loop;

  if l_missing > 0 then
    raise_application_error(-20001, l_missing || ' identity table(s) missing after install');
  end if;

  dbms_output.put_line('[INFO] All seven identity tables present');
end;
/
