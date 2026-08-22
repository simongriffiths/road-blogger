# Backport note — Auth0 for road-kit and road-cal

**Written 2026-08-22, phase 10 of `build-plan-01-auth0-adoption.md`.** road-blogger now proves the
Auth0 half of road-kit's authentication contract works end to end. road-kit and road-cal
themselves are untouched by that work and remain on the local JWT scaffold. This note is what
either would actually have to do to make the same move — written now, while the port is fresh,
rather than re-derived later.

It is a plan for future work, not a commitment to do it. Nothing here has been started in either
repository.

---

## 1. The one thing road-blogger had that they won't

`spec-patch-01-auth0-adoption.md` §3.4: road-blogger installed Auth0 from a schema with **no
principal rows at all**, so it never had to migrate anything — it just seeded fresh rows keyed on
Auth0 identities from the start. That is the main reason road-blogger, not road-kit or road-cal,
was the right place to prove this.

road-kit and road-cal do not have that luxury. Both already have `ROAD_PRINCIPALS` rows keyed on
the scaffold's issuer/subject shape: issuer `urn:road:<app>:<env>`, subject `ADMIN` / `USER1` /
`USER2` (see `spec-patch-01-auth0-adoption.md` §3.4). Repointing either one at Auth0 means those
rows stop resolving — a scaffold-keyed principal is invisible to `road_ctx_pkg.begin_request` once
the JWT profile's issuer changes, because `begin_request` reads the issuer from the profile, not
from the row.

**The migration is therefore not "swap the token source," it is "swap the token source and re-key
every existing principal, carrying its role grants across."** For an application with real users
holding real grants — which road-kit and road-cal have, and road-blogger did not — that second part
is the actual work, and it is exactly the part this note exists to plan for, because nobody has
done it yet.

## 2. What gets removed (spec-patch-01 §3.1)

The same seven artefacts road-blogger never installed:

| Artefact | What it does today |
|---|---|
| `db/package_specs/jwt_scaffold_auth_api.pks`, `.pkb` | Checks passwords, mints and signs tokens |
| `db/tables/jwt_scaffold_config.*` | Holds issuer, audience, scope list, lifetime, the private signing key |
| `api/modules/auth/` | Serves `/jwt-auth/login` and the JWKS document |
| `bin/ensure-auth-key.sh` | Generates a per-environment RSA signing key |
| `bin/rotate-scaffold-credential.sh` | Changes the hardcoded passwords |
| `src/api/auth.ts` | Posts username and password to the login endpoint |
| `LoginPage.tsx` (the form) | The username/password form itself |

Auth0 replaces every one of these. Nothing here is road-kit- or road-cal-specific to design —
it is a straight removal, same as road-blogger's Job 1 in §5 of the spec patch, except road-blogger
did it by never adding these files rather than by deleting them.

## 3. What gets changed (spec-patch-01 §3.2)

| Artefact | Change |
|---|---|
| ORDS JWT profile registration | Same `ORDS_SECURITY.CREATE_JWT_PROFILE` call. Issuer, audience and key address repoint to Auth0. |
| `deploy/create/80_standalone.sql.tmpl` | Stops seeding the scaffold config table. Registers the profile only. |
| `bin/render-auth-config.sh` | Renders Auth0's values instead. |
| `src/utils/auth.ts`, `src/api/client.ts` | Where the token comes from changes; what they do with it does not. |
| `bin/get-test-token.sh` and the auth test scripts | Need a different token source. |
| `LoginPage.tsx` (behaviour) | A "Sign in" button that redirects to Auth0, instead of a form. |

## 4. What stays untouched (spec-patch-01 §3.3)

`ROAD_CTX_PKG`, `ROAD_PRINCIPALS`, `ROAD_ROLES`, `ROAD_PERMISSIONS`, `ROAD_ROLE_PERMISSIONS`,
`ROAD_PRINCIPAL_ROLES`, `ROAD_CONFIG`, `ROAD_ADMIN_API` and its addresses, `ERROR_API`,
`SESSION_API`, `/session/me/`, every `begin_request`/`require_permission` call, the ORDS privilege
model, the React administration screens. This holds for the same reason it held for road-blogger:
`begin_request` reads the issuer from the JWT profile rather than being told it, so repointing the
profile is enough to change identity provider without touching any of this.

## 5. The migration itself — road-kit and road-cal each need

1. **Inventory existing principals.** `select issuer, subject, ... from road_principals` in each
   schema. Every row using the scaffold's `urn:road:<app>:<env>` issuer needs a plan.
2. **Create the Auth0 objects** per `planning/auth0-manual-setup.md` (road-blogger's copy is the
   worked example — API, application(s), roles, users) and repoint the JWT profile, per §3.2 above.
3. **Re-key each principal row.** For every existing scaffold principal that should keep its
   identity and grants: create or identify the matching Auth0 user, then either
   - update the `ROAD_PRINCIPALS` row's `issuer`/`subject` in place to the Auth0 values, or
   - insert a new Auth0-keyed row and re-point its `ROAD_PRINCIPAL_ROLES` grants at the new
     `principal_id`, then retire the old row.

   Neither road-kit nor road-cal has done either of these yet, so there is no precedent in this
   codebase to copy — this is genuinely new work, not a port.
4. **Decide what happens to `ADMIN`/`USER1`/`USER2`.** These are almost certainly dev/test
   fixtures rather than real identities. If so, the honest move is probably to seed fresh
   Auth0-keyed test principals (as road-blogger did, `db/setup/seed_test_principal.dev.sql` and
   `db/setup/seed_viewer_test_principal.dev.sql`) rather than re-key fixtures that were never real
   people. Confirm this per-application rather than assuming — a shared dev database might have a
   real person's grants sitting on what looks like a fixture subject.
5. **Update tests and docs** per §11 of the spec patch and the equivalent of this build's phase 10
   — `docs/open-decisions.md`, `docs/security-and-privacy.md`, `docs/hardening-checklist.md`,
   `README.md`, and the three specs this same phase re-synced in road-blogger (they should already
   be current in road-kit/road-cal, since road-cal was the source road-blogger copied from — check
   road-kit's copies specifically, since `authentication-spec-v1.md`'s Provenance section already
   states road-kit is not where §9–11 of that spec is implemented).

## 6. What this is not

This is not a decision to migrate road-kit or road-cal now, and not an estimate — sizing this
properly needs an actual principal inventory in each schema, which this note does not do. It is
the plan to have ready when that migration is decided.
