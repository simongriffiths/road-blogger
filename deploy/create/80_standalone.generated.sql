whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Deploy standalone database objects, then register the schema-level ORDS JWT profile so
--   ORDS validates Auth0-issued access tokens.
-- Approach: Run the existing scheduler job script, then delete and recreate the JWT profile from
--   values rendered by bin/render-auth-config.sh.
-- Reason: build-plan-01-auth0-adoption.md phase 1. ORDS must trust Auth0 before any privilege can
--   usefully protect an endpoint. Rendered rather than committed with literals because issuer and
--   audience are per-environment, and spec-patch-01 section 3.2 records that per-environment
--   values baked into deploy scripts are how road-cal's outage happened.
-- Expected objects:
--   Scheduler jobs (unchanged)
--   ORDS JWT profile (schema-level, one per schema)
-- Risk: Medium. A wrong jwk_url produces tokens that fail validation with a generic ORDS 401 and
--   no useful diagnostic. Deliberately does NOT call ords.enable_schema: db-history records two
--   prior failures with ORA-20049 "Cannot alter the url mapping while the schema is enabled"
--   (20260529_122219, 20260601_120600). The schema is already enabled as roadblogdev by
--   db/admin/create-road-blogger-free-dev-user.sql and must not be re-enabled here.
-- Prior history checked: 00_full and 90_rest failures reviewed in db-history; no prior JWT profile
--   work exists for this project.
-- END INTENT

-- GENERATED FILE - DO NOT EDIT.
-- Rendered from deploy/create/80_standalone.sql.tmpl by bin/render-auth-config.sh.
-- Edits here are lost on the next render. Change the template instead.

prompt === deploy standalone database objects ===
@db/scheduler/scheduler_jobs.sql

prompt === register the ORDS JWT profile for Auth0 ===

-- One JWT profile per schema. Deleted first so the script is re-runnable: create_jwt_profile
-- SNAPSHOTS these values rather than reading them live, so re-registering is the only way to pick
-- up a change.
begin
  ords_security.delete_jwt_profile;
exception
  when others then
    null;
end;
/

begin
  ords_security.create_jwt_profile(
    -- Identifiers. Compared as text, never fetched. The trailing slash on the issuer is part of
    -- the value Auth0 puts in the token and must match exactly.
    p_issuer          => 'https://dev-w22pb5hyqzah8s5o.uk.auth0.com/',
    p_audience        => 'https://api.roadblogger.simongriffiths.io',

    -- A locator, unlike the two above: ORDS fetches this over the network, from the database, at
    -- validation time, to get the public key that verifies the signature.
    p_jwk_url         => 'https://dev-w22pb5hyqzah8s5o.uk.auth0.com/.well-known/jwks.json',

    p_description     => 'Auth0 JWT profile for ROAD Blogger',

    -- Clock tolerance between Auth0 and this database.
    p_allowed_skew    => 30,

    -- Maximum age of a token, measured from its iat claim. Must be at least the access token
    -- lifetime configured on the Auth0 API, or valid unexpired tokens are refused once they pass
    -- this age. Auth0's default lifetime is 86400 seconds; shorten both together, never one alone.
    p_allowed_age     => 86400,

    -- null means scope-based: ORDS looks for the privilege name in the token's scope or scp claim.
    -- Verified 2026-08-21 that Auth0 populates scope, and filters it per user by role -- an ADMIN
    -- token carried road.admin.rw and a USER token did not. Set this to a claim name only if
    -- switching to role-based authorisation, which would be a different design.
    p_role_claim_name => null
  );
  commit;
end;
/

prompt === JWT profile registered ===
select issuer, audience, jwk_url
  from user_ords_jwt_profile;
