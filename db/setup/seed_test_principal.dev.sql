whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Seed a principal for the machine-to-machine test login, so the endpoint conformance
--   tests can establish session context.
-- Approach: Create a ROAD_PRINCIPALS row keyed on the client-credentials subject, and grant it
--   road.system_admin plus the default role. Refuses to run outside a development schema.
-- Reason: build-plan-01-auth0-adoption.md phase 8. A client-credentials token has no person behind
--   it, so its subject is '<client_id>@clients' rather than 'auth0|...'. It passes ORDS -- the
--   signature, issuer, audience and scope are all correct -- and is then refused by begin_request,
--   which finds no principal. A valid token producing a 401 from inside the handler, which reads
--   like a broken permission model rather than a missing row.
-- Expected objects:
--   ROAD_PRINCIPALS: one row for the test client
--   ROAD_PRINCIPAL_ROLES: road.system_admin and the default role for it
-- Risk: HIGH IF RUN IN PRODUCTION, and the guard below is the control rather than the file name.
--   This creates an administrative identity for a credential that lives in a test runner's
--   environment. In dev and test that is a deliberate convenience; in production it is a standing
--   back door with no expiry and no person attached.
-- Prior history checked: 20260821_150119 seeded principals 1 and 8. No prior test principal exists.
-- END INTENT

set serveroutput on size unlimited

-- Autonomous Database enables parallel DML by default, and every insert below both READS and WRITES
-- the table it targets, through its NOT EXISTS guard. That combination raises ORA-12860 "deadlock
-- detected while waiting for a sibling row lock", reported through a parallel query server. Observed
-- here on 20260821_190x, and it is the same cause as the unexplained ORA-12860 during phase 2's
-- cleanup -- which was worked around by committing between statements rather than understood.
--
-- db/config/road_rbac.seed.dev.sql disables it for the same reason. Parallelism is worthless for a
-- handful of rows.
alter session disable parallel dml;

-- The client id is written literally, not as a SQLcl substitution variable: bin/run-sql.sh runs with
-- `set define off`, so an &-prefixed name is passed through as text. A first attempt created a
-- principal whose subject was the literal string '&test_client_id@clients'.
--
-- Per-environment value in a committed script, which spec-patch-01 section 3.2 warns about -- hence
-- the .dev.sql suffix and the schema guard below, matching app_config.seed.dev.sql.

prompt === seed the machine-to-machine test principal ===

declare
  c_subject      constant varchar2(255) := 'LZXYDH9WzP05DqiI0du5vPpJ23Su29pC@clients';
  l_schema       varchar2(128) := sys_context('USERENV', 'CURRENT_SCHEMA');
  l_issuer       varchar2(512 char);
  l_principal_id road_principals.principal_id%type;
  l_default_role road_config.config_value%type;
begin
  -- The guard. Matching on the schema name rather than on a passed-in flag, because a flag is
  -- something a hurried operator overrides and a schema name is what it is. Any schema that is not
  -- recognisably a development or test one is refused outright.
  if l_schema not like '%\_DEV' escape '\' and l_schema not like '%\_TEST' escape '\' then
    raise_application_error(-20001,
      'Refusing to seed a test principal in ' || l_schema || '. This script creates an '
      || 'administrative identity for a credential held outside the database, which is acceptable '
      || 'in dev and test and is a back door anywhere else.');
  end if;

  dbms_output.put_line('[INFO] Schema ' || l_schema || ' accepted as non-production');

  select issuer into l_issuer from user_ords_jwt_profile;

  begin
    select principal_id into l_principal_id
      from road_principals
     where issuer = l_issuer and subject = c_subject;
    dbms_output.put_line('[INFO] Test principal already exists: ' || l_principal_id);
  exception
    when no_data_found then
      insert into road_principals (issuer, subject, display_name)
      values (l_issuer, c_subject, 'Endpoint test login (machine-to-machine)')
      returning principal_id into l_principal_id;
      dbms_output.put_line('[INFO] Created test principal ' || l_principal_id
                           || ' for ' || c_subject);
  end;

  -- road.system_admin, because the conformance suite calls /access/* and those endpoints require
  -- road.role.grant. Deliberately NOT blog.admin: the tests never exercise a GDPR operation, and an
  -- identity that can erase subscribers should not exist for the sake of a test suite.
  insert into road_principal_roles (principal_id, role_name)
  select l_principal_id, 'road.system_admin' from dual
   where not exists (select 1 from road_principal_roles
                      where principal_id = l_principal_id and role_name = 'road.system_admin');

  -- The default role too, for session.read. Without it /session/me/ refuses the test login, which
  -- is the very first assertion in the conformance table.
  select config_value into l_default_role
    from road_config where config_key = 'default_principal_role';

  insert into road_principal_roles (principal_id, role_name)
  select l_principal_id, l_default_role from dual
   where l_default_role is not null
     and not exists (select 1 from road_principal_roles
                      where principal_id = l_principal_id and role_name = l_default_role)
     and exists (select 1 from road_roles where role_name = l_default_role);

  commit;

  dbms_output.put_line('[OK  ] Test principal ' || l_principal_id || ' ready');
end;
/

prompt === principals now ===
select p.principal_id, p.subject, p.display_name,
       (select listagg(pr.role_name, ', ') within group (order by pr.role_name)
          from road_principal_roles pr where pr.principal_id = p.principal_id) as roles
  from road_principals p
 order by p.principal_id;

