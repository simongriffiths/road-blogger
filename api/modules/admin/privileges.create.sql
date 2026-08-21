whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Replace the ORDS-role-based admin privilege with a scope-based one, so Auth0 access
--   tokens can reach the protected admin endpoints.
-- Approach: Delete the old admin.privilege, then define blog.api over the same URL patterns with
--   an EMPTY roles array.
-- Reason: build-plan-01-auth0-adoption.md phase 1. The old privilege required the ORDS role
--   'SQL Developer', which only ORDS first-party authentication can supply because it maps to a
--   database account. An Auth0 token carries no ORDS roles, so every valid token would be refused
--   -- see spec-patch-01 section 6.2.
-- Expected objects:
--   ORDS privilege blog.api over /admin/*
--   ORDS privilege admin.privilege REMOVED
-- Risk: Medium. Between this running and the React app sending a token (phase 5), the admin page
--   is unusable. That outage is expected and is recorded in build-plan-01 section 0.3. Public
--   endpoints -- subscribe, unsubscribe, analytics, search -- are unaffected: they are public
--   because no privilege pattern matches them, and this script adds no pattern that does.
-- Prior history checked: db-history holds no prior privilege work beyond the inline definition in
--   admin/module.create.sql, which this replaces. Two prior 00_full failures with ORA-20049 came
--   from calling ords.enable_schema in the deploy chain; nothing here calls it.
-- END INTENT

-- Remove the superseded privilege. Leaving it would keep requiring the 'SQL Developer' ORDS role
-- on /admin/*, which no Auth0 token can satisfy.
begin
  ords.delete_privilege(p_name => 'admin.privilege');
exception
  when others then
    null;
end;
/

begin
  ords.delete_privilege(p_name => 'blog.api');
exception
  when others then
    null;
end;
/

declare
  -- l_roles is DELIBERATELY LEFT EMPTY and that is the substance of this change.
  --
  -- ORDS roles are a second requirement layered on top of the scope check -- the caller must hold
  -- the named ORDS role AS WELL AS presenting the privilege name in the token. Under a scope-based
  -- JWT profile ORDS reads no claim for role names, so a token conveys no ORDS roles at all and the
  -- requirement can never be met. Naming any role here refuses every correct token, with a response
  -- that says nothing about roles and looks exactly like a mistyped audience.
  l_roles    owa.vc_arr;
  l_patterns owa.vc_arr;
begin
  -- Patterns are relative to the schema's ORDS base path, so /admin/* here means
  -- /ords/roadblogdev/admin/* over HTTP.
  l_patterns(1) := '/admin/*';

  ords.define_privilege(
    p_privilege_name => 'blog.api',
    p_roles          => l_roles,
    p_patterns       => l_patterns,
    p_label          => 'ROAD Blogger Admin API',
    p_description    => 'Protects the ROAD Blogger admin endpoints. The privilege name is also the '
                     || 'scope name Auth0 must issue -- ORDS matches the two as text.'
  );

  commit;
end;
/

-- USER_ORDS_PRIVILEGE_MAPPINGS carries the privilege name itself, so no join is needed. Note the
-- column is NAME, not PRIVILEGE_NAME -- an earlier version of this query used the latter and failed
-- with ORA-00904 (run 20260821_143448), after the privilege had already been created and committed.
prompt === privilege patterns in this schema ===
select m.name as privilege_name,
       m.pattern
  from user_ords_privilege_mappings m
 order by m.name, m.pattern;
