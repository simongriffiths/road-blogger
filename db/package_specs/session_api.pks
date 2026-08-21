create or replace package session_api as

  -- Session identity reporting for the /session/me/ endpoint.
  --
  -- PORTED FROM road-kit 2026-08-21 AND ADAPTED. road-kit's version reads issuer, audience and
  -- scope from JWT_SCAFFOLD_CONFIG, the development scaffold's single configuration row. ROAD
  -- Blogger has no scaffold -- Auth0 issues the tokens -- so those three functions were rewritten.
  -- See the body for what each now does. This is one of the few places the provider swap was NOT
  -- transparent, and it is recorded in build-plan-01-auth0-adoption.md phase 3.

  procedure assert_authenticated(
    p_current_user in varchar2
  );

  function is_authenticated(
    p_current_user in varchar2
  ) return boolean;

  function get_principal(
    p_current_user in varchar2
  ) return varchar2;

  -- Read from the schema's own ORDS JWT profile, which is the only place the database knows them.
  function get_issuer return varchar2;
  function get_audience return varchar2;

  -- Always returns NULL under an external identity provider. See the body: the scope is a per-token
  -- claim and ORDS does not expose it to PL/SQL. Kept so the /session/me/ response shape is
  -- unchanged from road-cal's, which the React client's types already match.
  function get_scope return varchar2;

end session_api;
/
