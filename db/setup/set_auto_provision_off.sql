whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Set road_config.auto_provision_principals to 'N' on a schema already seeded with 'Y'.
-- Approach: Targeted UPDATE of the single config row, then read it back and fail if it did not
--   take.
-- Reason: The seed at 20260821_145157 wrote 'Y'. db/config/road_rbac.seed.dev.sql now writes 'N',
--   but every insert there is guarded by NOT EXISTS -- deliberately, so a re-deploy never undoes an
--   operator's changes -- which means the seed will NOT correct an existing row. This script is how
--   the existing row moves.
--
--   The decision: ROAD Blogger has no signup journey. Both users were created by hand in Auth0, so
--   there is nobody to auto-discover, and 'Y' would let any account the shared Auth0 tenant
--   authenticates obtain a principal here on first request. Must land BEFORE phase 3 deploys
--   /session/me/, which is the first endpoint to call begin_request and therefore the first that
--   could provision anyone.
-- Expected objects:
--   ROAD_CONFIG: one row updated (auto_provision_principals = 'N')
-- Risk: Low, and reversible by the same UPDATE with 'Y'. The effect is that an unknown subject is
--   refused at begin_request rather than provisioned -- which is a denial, not a data change.
-- Prior history checked: 20260821_145157 road_rbac.seed.dev seeded 'Y'; 20260821_145335 confirmed
--   empirically that an unknown subject was admitted and a principal committed.
-- END INTENT

set serveroutput on size unlimited

prompt === set auto_provision_principals = N ===

declare
  l_before road_config.config_value%type;
  l_after  road_config.config_value%type;
begin
  select config_value into l_before
    from road_config where config_key = 'auto_provision_principals';

  dbms_output.put_line('[INFO] before: ' || l_before);

  if l_before = 'N' then
    dbms_output.put_line('[INFO] already N - nothing to do');
    return;
  end if;

  update road_config
     set config_value = 'N',
         description  = 'Y creates a principal on first authentication, granting '
                     || 'default_principal_role. N denies an unknown subject, which is rule 3''s '
                     || 'fail-closed default. ROAD Blogger uses N: there is no signup journey, both '
                     || 'users were created by hand, and the Auth0 tenant is shared with Quorate.',
         updated_at   = systimestamp
   where config_key = 'auto_provision_principals';

  if sql%rowcount <> 1 then
    rollback;
    raise_application_error(-20001, 'Expected to update exactly 1 row, updated ' || sql%rowcount);
  end if;

  commit;

  select config_value into l_after
    from road_config where config_key = 'auto_provision_principals';

  if l_after <> 'N' then
    raise_application_error(-20001, 'Update did not take: value is ' || l_after);
  end if;

  dbms_output.put_line('[OK  ] after:  ' || l_after);
end;
/

prompt === config now ===
select config_key, config_value from road_config order by config_key;
