whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Seed a principal for the narrow-scope viewer test application, so the role-separation
--   suite's TEST_TOKEN_NO_ADMIN assertions can establish session context now that phase 9 put a
--   real require_permission check behind /admin/status.
-- Approach: Create a ROAD_PRINCIPALS row keyed on the viewer app's client-credentials subject, and
--   grant it blog.viewer and nothing else. Refuses to run outside a development or test schema.
--   Modeled on seed_test_principal.dev.sql, but deliberately narrower: that script grants
--   road.system_admin plus the default role because the full-scope test token needs to reach
--   /access/* and /session/me/; this principal exists only to prove a token holding just
--   blog.reports.read reaches /admin/status and nothing more, so it gets only blog.viewer.
-- Reason: planning/handover-2026-08-21.md section 5. Left undone in the phase 9 commit because the
--   viewer application's client id had not been recorded anywhere; Simon supplied it directly:
--   sZppcsuRbznxvOgtQoxBa50nXEEXZY8c (see bin/get-test-token.sh --viewer and
--   ROAD_TEST_VIEWER_CLIENT_ID). Without this row, begin_request finds no principal for that
--   subject and the narrow token gets a 401 from inside the handler -- which reads like phase 9
--   broke scope checking, not like a missing seed row.
-- Expected objects:
--   ROAD_PRINCIPALS: one row for the viewer test client
--   ROAD_PRINCIPAL_ROLES: blog.viewer for it, and nothing else
-- Risk: Medium. Lower than seed_test_principal.dev.sql -- blog.viewer holds only
--   blog.reports.read, not road.system_admin -- but it is still a standing credential with no
--   expiry and no person attached, hence the same schema guard.
-- Prior history checked: seed_test_principal.dev.sql (20260821_195825, principal for the
--   full-scope test client) is the only prior principal-seeding run; no viewer principal exists.
-- END INTENT

set serveroutput on size unlimited

-- Same ORA-12860 hazard as seed_test_principal.dev.sql -- the insert below both reads and writes
-- ROAD_PRINCIPAL_ROLES through its NOT EXISTS guard, and Autonomous Database enables parallel DML
-- by default. See that script's comment for the history.
alter session disable parallel dml;

-- Client id written literally, not as a SQLcl substitution variable -- bin/run-sql.sh runs with
-- `set define off`, so an &-prefixed name would pass through as literal text rather than expand.

prompt === seed the viewer test principal ===

declare
  c_subject      constant varchar2(255) := 'sZppcsuRbznxvOgtQoxBa50nXEEXZY8c@clients';
  c_role         constant varchar2(128) := 'blog.viewer';
  l_schema       varchar2(128) := sys_context('USERENV', 'CURRENT_SCHEMA');
  l_issuer       varchar2(512 char);
  l_principal_id road_principals.principal_id%type;
  l_role_exists  number;
begin
  -- The guard. Matching on the schema name rather than on a passed-in flag, because a flag is
  -- something a hurried operator overrides and a schema name is what it is. Any schema that is not
  -- recognisably a development or test one is refused outright.
  if l_schema not like '%\_DEV' escape '\' and l_schema not like '%\_TEST' escape '\' then
    raise_application_error(-20001,
      'Refusing to seed a test principal in ' || l_schema || '. This script creates an '
      || 'identity for a credential held outside the database, which is acceptable in dev and '
      || 'test and is a back door anywhere else.');
  end if;

  dbms_output.put_line('[INFO] Schema ' || l_schema || ' accepted as non-production');

  select count(*) into l_role_exists from road_roles where role_name = c_role;
  if l_role_exists = 0 then
    raise_application_error(-20002,
      c_role || ' does not exist yet. It is runtime data created through the admin UI in phase '
      || '4, not part of the RBAC seed, so a fresh environment must create it there first.');
  end if;

  select issuer into l_issuer from user_ords_jwt_profile;

  begin
    select principal_id into l_principal_id
      from road_principals
     where issuer = l_issuer and subject = c_subject;
    dbms_output.put_line('[INFO] Viewer test principal already exists: ' || l_principal_id);
  exception
    when no_data_found then
      insert into road_principals (issuer, subject, display_name)
      values (l_issuer, c_subject, 'Endpoint test login viewer (machine-to-machine, narrow scope)')
      returning principal_id into l_principal_id;
      dbms_output.put_line('[INFO] Created viewer test principal ' || l_principal_id
                           || ' for ' || c_subject);
  end;

  -- blog.viewer only, and deliberately nothing else -- not the default role, not
  -- road.system_admin. The point of this principal is to prove that a token carrying exactly
  -- blog.reports.read reaches /admin/status and nothing broader, so it should hold exactly that.
  insert into road_principal_roles (principal_id, role_name)
  select l_principal_id, c_role from dual
   where not exists (select 1 from road_principal_roles
                      where principal_id = l_principal_id and role_name = c_role);

  commit;

  dbms_output.put_line('[OK  ] Viewer test principal ' || l_principal_id || ' ready');
end;
/

prompt === principals now ===
select p.principal_id, p.subject, p.display_name,
       (select listagg(pr.role_name, ', ') within group (order by pr.role_name)
          from road_principal_roles pr where pr.principal_id = p.principal_id) as roles
  from road_principals p
 order by p.principal_id;
