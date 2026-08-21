whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Protect the role administration endpoints with the scope-based privilege road.admin.rw.
-- Approach: Delete then define, with an EMPTY roles array, over /access/*.
-- Reason: build-plan-01-auth0-adoption.md phase 4.
-- Expected objects:
--   ORDS privilege road.admin.rw over /access/*
-- Risk: Medium. These endpoints grant and revoke roles. Without this privilege they would be
--   PUBLIC -- phase 1's blog.api covers /admin/* and phase 3's session.me.read covers /session/*,
--   neither of which matches /access/.
-- Prior history checked: follows api/modules/admin/privileges.create.sql (20260821_143606) and
--   api/modules/session/privileges.create.sql, including the empty roles array.
-- END INTENT

-- ---------------------------------------------------------------------------------------------
-- This gate is REAL here, and in road-kit it is not. Worth stating, because road-kit's own copy of
-- this file says the opposite and a reader may arrive from there.
--
-- road-kit's comment: "The scaffold issues IDENTICAL scopes to every user, so every signed-in
-- caller carries road.admin.rw and ORDS admits them all... the ORDS privilege is currently
-- decorative and the permission check is what holds. It becomes meaningful once road-kit is the
-- issuer and can mint per-principal scopes."
--
-- ROAD Blogger meets that condition. Auth0 mints per-principal scopes, verified 2026-08-21: an
-- ADMIN token carried road.admin.rw and a USER token did not, from the same request for the same
-- three scopes. So an ordinary user is refused HERE, at the ORDS boundary, before any PL/SQL runs.
--
-- That does not make road_admin_api's require_permission redundant, and it must not be removed.
-- Two gates answer two different questions: ORDS asks whether this token may reach this address,
-- the package asks whether this principal may perform this operation. The second also holds for a
-- caller that is not an ORDS handler at all.
-- ---------------------------------------------------------------------------------------------

begin
  ords.delete_privilege(p_name => 'road.admin.rw');
exception
  when others then
    null;
end;
/

declare
  -- Empty, as in phases 1 and 3: an ORDS role is a second requirement that no Auth0 token can
  -- satisfy, and naming one here would refuse every correct token.
  l_roles    owa.vc_arr;
  l_patterns owa.vc_arr;
begin
  l_patterns(1) := '/access/*';

  ords.define_privilege(
    p_privilege_name => 'road.admin.rw',
    p_roles          => l_roles,
    p_patterns       => l_patterns,
    p_label          => 'ROAD Administration',
    p_description    => 'Protects the ROAD role administration endpoints. Issued by Auth0 only to '
                     || 'the ADMIN role, so an ordinary user is refused before any PL/SQL runs.'
  );

  commit;
end;
/

prompt === privilege patterns in this schema ===
select m.name as privilege_name,
       m.pattern
  from user_ords_privilege_mappings m
 order by m.name, m.pattern;
