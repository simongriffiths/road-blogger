whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Inspect Free ADB readiness before creating the ROAD Blogger development schema.
-- Approach: Query connected user, database identity, existing users, ORDS mappings, and related privileges without making changes.
-- Reason: Avoid overwriting an existing schema or colliding with an ORDS alias during bootstrap.
-- Expected objects:
--   Read-only diagnostic output
-- Risk: Low
-- Prior history checked: Admin bootstrap is outside normal run-sql.sh history; related deployment history was reviewed in db-history.
-- END INTENT

set define off
set serveroutput on size unlimited
set linesize 200
set pagesize 100

prompt === ROAD Blogger Free ADB preflight ===
prompt This script is read-only. It should be run as the Free ADB admin connection.

prompt
prompt === connected user ===
select user as connected_user from dual;

prompt
prompt === database identity ===
select sys_context('USERENV', 'DB_NAME') as db_name,
       sys_context('USERENV', 'SERVICE_NAME') as service_name,
       sys_context('USERENV', 'CON_NAME') as container_name
from   dual;

prompt
prompt === database version ===
select banner_full
from   v$version
where  banner_full like 'Oracle%Database%'
   or  banner_full like 'Oracle AI Database%';

prompt
prompt === candidate / nearby users ===
select username,
       account_status,
       created,
       default_tablespace
from   dba_users
where  username like 'ROAD\_BLOGGER%' escape '\'
   or  username like 'QUORATE%' escape '\'
order  by username;

prompt
prompt === ORDS-enabled schemas ===
select parsing_schema as schema,
       type as url_mapping_type,
       pattern as url_mapping_pattern,
       auto_rest_auth,
       status as enabled
from   ords_metadata.dba_ords_schemas
order  by parsing_schema;

prompt
prompt === ORDS module counts by schema ===
select s.parsing_schema as schema,
       count(distinct m.id) as module_count,
       count(distinct t.id) as template_count,
       count(h.id)          as handler_count
from   ords_metadata.dba_ords_schemas s
left   join ords_metadata.dba_ords_modules   m on m.schema_id = s.id
left   join ords_metadata.dba_ords_templates t on t.module_id = m.id
left   join ords_metadata.dba_ords_handlers  h on h.template_id = t.id
group  by s.parsing_schema
order  by s.parsing_schema;

prompt
prompt === ORDS aliases that may collide with ROAD Blogger defaults ===
select parsing_schema as schema,
       type as url_mapping_type,
       pattern as url_mapping_pattern,
       status as enabled
from   ords_metadata.dba_ords_schemas
where  lower(pattern) in ('blogdev', 'roadblogdev', 'road_blogger_free_dev')
order  by pattern;

prompt
prompt === preflight complete ===
