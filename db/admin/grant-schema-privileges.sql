whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Grant the four privileges the ROAD identity and permission model needs and the
--   ROAD Blogger schema does not yet hold.
-- Approach: Run from the road_blogger_free_admin connection. Verify the user exists, grant the
--   four privileges, then read them back from DBA_SYS_PRIVS and fail if any is missing.
-- Reason: build-plan-01-auth0-adoption.md phase 0a. deploy/create/65_contexts.sql cannot run
--   without CREATE ANY CONTEXT, and 96_assertions.sql cannot run without CREATE ASSERTION, so
--   phase 2 cannot deploy at all until this succeeds.
-- Expected objects:
--   No objects created. Four privileges granted to ROAD_BLOGGER_FREE_DEV.
-- Risk: Medium. CREATE ANY CONTEXT is genuinely broad -- see the comment on that grant below.
--   Surveyed before granting (logs/admin/runs/20260821_125322_context-survey): this schema shares
--   database GEB0D0F36A9A4B0_QUORATEDB with QUORATE_SCHEMA, ROAD_CAL_SCHEMA and ROAD_KIT_DEV, and
--   all three of those already hold CREATE ANY CONTEXT. This grant therefore sets no new precedent
--   and does not change the database's existing posture.
--   Deliberately does NOT run ALTER USER: road-cal's equivalent script sets a 500M quota, and
--   ROAD_BLOGGER_FREE_DEV was created with QUOTA UNLIMITED. Copying that script wholesale would
--   silently reduce it.
-- Prior history checked: db-history holds no prior grant or context work for this project. One
--   related precedent: 20260528_125839 deploy/create/00_full.sql FAILED with ORA-27486
--   insufficient privileges on DBMS_SCHEDULER, so privilege limits here are real and have bitten
--   before.
-- END INTENT

set define on
set verify off
set feedback on
set serveroutput on size unlimited
set linesize 200

prompt
prompt === ROAD Blogger — Grant Schema Privileges ===
prompt Run from the road_blogger_free_admin connection, not from the application schema.
prompt Grants are additive and this script is safe to re-run.
prompt

define schema_user = 'ROAD_BLOGGER_FREE_DEV'

declare
  l_exists number;
begin
  select count(*)
    into l_exists
    from dba_users
   where username = upper('&&schema_user');

  if l_exists = 0 then
    raise_application_error(-20002, 'User does not exist: ' || upper('&&schema_user'));
  end if;
end;
/

-- The ROAD_CTX application context is created with
--   create or replace context ROAD_CTX_<schema> using road_ctx_pkg;
-- Oracle offers no schema-scoped form of this. CREATE ANY CONTEXT is therefore broader than it
-- looks: it also permits altering or dropping contexts owned by other schemas on this database.
-- Granted because the context is framework baseline for every ROAD application, and because the
-- USING clause is the security control that stops application code writing its own identity.
grant create any context to &&schema_user;

-- DROP is a separate privilege from CREATE. Without it deploy/drop/65_contexts.sql cannot remove
-- the context (ORA-41726), and a teardown-then-rebuild silently leaves the old definition behind.
grant drop any context to &&schema_user;

-- Needed by deploy/create/96_assertions.sql, which enforces at the database that a RESERVED
-- permission is only ever attached to a role by a deploy and never by a logged-in session. A CHECK
-- constraint cannot express it, because is_reserved lives on ROAD_PERMISSIONS rather than on the
-- row being inserted.
--
-- CREATE ASSERTION, deliberately NOT CREATE ANY ASSERTION: the schema constrains its own tables
-- and nothing else. Contrast CREATE ANY CONTEXT above, which is broad only because Oracle provides
-- no narrower form.
grant create assertion to &&schema_user;

-- Baseline parity with road-kit. deploy/create/30_synonyms.sql is currently an empty stage in this
-- project, so nothing exercises this yet; granted so the deploy chain does not fail the first time
-- something does.
grant create synonym to &&schema_user;

-- Deliberately NOT granted: EXECUTE on UTL_ENCODE and UTL_I18N, which road-cal's equivalent script
-- includes. Those are needed only by JWT_SCAFFOLD_AUTH_API, which ROAD Blogger never installs --
-- Auth0 signs the tokens. ROAD_CTX_PKG, ROAD_ADMIN_API and ERROR_API reference none of them.

prompt
prompt === Verification ===

declare
  type t_privs is table of varchar2(40);
  l_required t_privs := t_privs(
    'CREATE ANY CONTEXT',
    'DROP ANY CONTEXT',
    'CREATE ASSERTION',
    'CREATE SYNONYM'
  );
  l_found   number;
  l_missing number := 0;
begin
  for i in 1 .. l_required.count loop
    select count(*)
      into l_found
      from dba_sys_privs
     where grantee = upper('&&schema_user')
       and privilege = l_required(i);

    if l_found = 0 then
      dbms_output.put_line('[FAIL] NOT GRANTED: ' || l_required(i));
      l_missing := l_missing + 1;
    else
      dbms_output.put_line('[OK]   ' || l_required(i));
    end if;
  end loop;

  if l_missing > 0 then
    raise_application_error(
      -20003,
      l_missing || ' required privilege(s) missing after grant -- see [FAIL] lines above'
    );
  end if;

  dbms_output.put_line('[INFO] All four privileges present on ' || upper('&&schema_user'));
end;
/

undefine schema_user

exit success
