create or replace package body session_api as

  -- Issuer and audience come from the schema's registered ORDS JWT profile. That is deliberately
  -- the same place road_ctx_pkg.resolve_issuer reads from, so the identity the endpoint REPORTS and
  -- the identity it RESOLVES can never disagree -- two sources would eventually drift and the
  -- symptom would be a session that reports one issuer while matching principals against another.
  --
  -- road-kit reads these from JWT_SCAFFOLD_CONFIG instead. That table does not exist here.
  function profile_issuer return varchar2 is
    l_issuer varchar2(512 char);
  begin
    select issuer into l_issuer from user_ords_jwt_profile;
    return l_issuer;
  exception
    when no_data_found then
      -- No profile registered means ORDS cannot validate any token, so nothing should have reached
      -- this package. Return null rather than raising: this is a reporting function, and a null in
      -- a diagnostic response is more useful than a 500 that hides the real state.
      return null;
    when too_many_rows then
      return null;
  end profile_issuer;

  function profile_audience return varchar2 is
    l_audience varchar2(512 char);
  begin
    select audience into l_audience from user_ords_jwt_profile;
    return l_audience;
  exception
    when no_data_found then
      return null;
    when too_many_rows then
      return null;
  end profile_audience;

  function normalize_principal(
    p_current_user in varchar2
  ) return varchar2 is
  begin
    -- TRIMMED BUT NOT UPPERCASED, and the difference matters.
    --
    -- road-kit applies upper(trim(...)) here, which is safe for the scaffold because its subjects
    -- are the literal usernames ADMIN, USER1 and USER2. Auth0 subjects are case-sensitive opaque
    -- strings: upper() would turn auth0|6a8843653869644410786a7f into AUTH0|6A8843653869644410786A7F,
    -- which is not the caller's subject and matches no row in ROAD_PRINCIPALS.
    --
    -- Nothing currently resolves a principal through this function -- road_ctx_pkg.begin_request
    -- takes :current_user directly -- so uppercasing here would have corrupted only the reported
    -- value. It is fixed anyway: a function called get_principal that returns something which is
    -- not the principal is a trap set for whoever uses it next.
    return trim(p_current_user);
  end normalize_principal;

  procedure assert_authenticated(
    p_current_user in varchar2
  ) is
  begin
    if not is_authenticated(p_current_user) then
      raise_application_error(-20001, 'Authenticated session context is required');
    end if;
  end assert_authenticated;

  function is_authenticated(
    p_current_user in varchar2
  ) return boolean is
  begin
    return get_principal(p_current_user) is not null;
  end is_authenticated;

  function get_principal(
    p_current_user in varchar2
  ) return varchar2 is
  begin
    return normalize_principal(p_current_user);
  end get_principal;

  function get_issuer return varchar2 is
  begin
    return profile_issuer;
  end get_issuer;

  function get_audience return varchar2 is
  begin
    return profile_audience;
  end get_audience;

  function get_scope return varchar2 is
  begin
    -- NULL, always, and this is correct rather than unfinished.
    --
    -- Under the scaffold, scope was a column in JWT_SCAFFOLD_CONFIG: one list issued to every user,
    -- so the database could read back what it had handed out. Under Auth0 the scope is a per-token
    -- claim that varies by the signer's role -- verified 2026-08-21, where an ADMIN token carried
    -- road.admin.rw and a USER token did not -- and ORDS exposes only :current_user to PL/SQL, not
    -- the rest of the token. The database therefore cannot know this caller's scope.
    --
    -- Returning a stored value here would be worse than null: it would report a scope the caller
    -- may not hold. A client that needs its own scopes already has the token they are in.
    return null;
  end get_scope;

end session_api;
/
