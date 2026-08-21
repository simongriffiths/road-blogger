whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Protect the /session/ endpoints with the scope-based privilege session.me.read.
-- Approach: Delete then define, with an EMPTY roles array, over /session/*.
-- Reason: build-plan-01-auth0-adoption.md phase 3. The privilege name is also the Auth0 permission
--   name and the text ORDS looks for in the token's scope claim -- all three are one string, and
--   session.me.read is already granted to both the ADMIN and USER Auth0 roles (verified
--   2026-08-21).
-- Expected objects:
--   ORDS privilege session.me.read over /session/*
-- Risk: Low. Adds protection to a module that has no other guard. Phase 1's blog.api covers
--   /admin/* only, so without this /session/me/ would be public -- and it reports a principal's
--   roles and permissions.
-- Prior history checked: phase 1's api/modules/admin/privileges.create.sql is the pattern this
--   follows, including the empty roles array and the ORA-00904 fix in its verification query.
-- END INTENT

begin
  ords.delete_privilege(p_name => 'session.me.read');
exception
  when others then
    null;
end;
/

declare
  -- Empty, as in phase 1. An ORDS role is a second requirement on top of the scope check and no
  -- Auth0 token can carry one; naming a role here would refuse every correct token.
  l_roles    owa.vc_arr;
  l_patterns owa.vc_arr;
begin
  -- The whole module, not just me/. There is one endpoint today and nothing under /session/ should
  -- ever be public -- a narrower pattern would silently leave a future sibling endpoint unguarded.
  l_patterns(1) := '/session/*';

  ords.define_privilege(
    p_privilege_name => 'session.me.read',
    p_roles          => l_roles,
    p_patterns       => l_patterns,
    p_label          => 'ROAD Session Me Read',
    p_description    => 'Protects the ROAD session endpoints. Held by every signed-in person: it '
                     || 'grants only the ability to read your own identity, not any application '
                     || 'operation.'
  );

  commit;
end;
/

prompt === privilege patterns in this schema ===
select m.name as privilege_name,
       m.pattern
  from user_ords_privilege_mappings m
 order by m.name, m.pattern;
