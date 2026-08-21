# Build Plan — Spec Patch 01 (Auth0 in Place of the JWT Scaffold)

**Implements:** `planning/spec-patch-01-auth0-adoption.md` v2.0.

**Written:** 2026-08-20. **Nothing started.**

**Manual setup:** Auth0 console steps are in `planning/auth0-manual-setup.md`. Phase 0 cannot
complete without them.

---

## 0. Shape of the work

### 0.1 What is being built

ROAD Blogger takes road-cal's authorisation model whole, and takes its tokens from Auth0 instead of
from the development scaffold. Most of the work is porting code that already runs in road-cal; the
Auth0 part is small. The deliverable is the demonstration that road-kit's authentication contract
supports two providers with no change to application code.

### 0.2 Ordering principle, inherited from road-cal

> *Nothing that can fail open is built before the thing that proves it doesn't.*

Applied here: the conformance suite and the handler-coverage check (phase 8) come **before** the
handler wiring (phase 9). Written afterwards they would be shaped by the result and would prove
nothing. This is why phase 9 is second-to-last despite being the obvious place to start.

### 0.3 The one unavoidable outage

**Phase 1 breaks the admin page.** The moment ORDS starts requiring an Auth0 token, the existing
React app — which sends no token at all — gets 401 on every call. It stays broken until phase 5.

Options: accept a broken admin page for the duration, or hold phase 1 back and deploy it together
with phase 5. Given a single operator and a read-only statistics page, accepting the outage is
simpler and is assumed below. **It should be a decision, not a discovery.**

### 0.4 Phases

| Phase | Output | Size | Blocked by |
|---|---|---|---|
| 0 | Database grants, Auth0 tenant configured, values captured | 0.5 day | needs a privileged database account |
| 1 | ORDS trusts Auth0; privileges redefined | 1 day | 0 |
| 2 | Six tables, session context, 403 contract, seed | 2–3 days | 0 |
| 3 | `/session/me/` answering from Auth0 identity | 0.5 day | 1, 2 |
| 4 | Role administration API | 2 days | 2 |
| 5 | React sign-in — admin page working again | 1.5 days | 1 |
| 6 | React session and permission awareness | 0.5 day | 3, 5 |
| 7 | React administration screens | 3 days | 4, 6 |
| 8 | Conformance suite and handler-coverage check | 1.5 days | 3 |
| 9 | Wire the handlers: reports and GDPR | 2 days | 8 |
| 10 | Documentation, spec re-sync, backport note | 0.5 day | all |

**Total: 14.5–15.5 days.**

---

## Phase 0 — Prerequisites

**Nothing else can start until this completes.** Two halves, both outside the codebase.

### 0a. Database grants — **COMPLETE 2026-08-21**

Done via `db/admin/grant-schema-privileges.sql`, run from the `road_blogger_free_admin` connection.
All four privileges granted and verified effective in the schema's own session
(`logs/dev/runs/20260821_125448_post-grant-verify_19805.log`).

**Three findings from doing it, all of which matter later:**

1. **One database, one schema per application — by design and by constraint.** `DB_NAME` is
   `GEB0D0F36A9A4B0_QUORATEDB`, holding `QUORATE_SCHEMA`, `ROAD_CAL_SCHEMA`, `ROAD_KIT_DEV` and
   `ROAD_BLOGGER_FREE_DEV`. The Oracle tenancy is a free one and allows only two Autonomous
   Databases, so a database per application is not available. "Free" in the `..._FREE_DEV` naming
   refers to the **tenancy**, not to a dedicated instance. Every per-app `..._admin` saved
   connection points at the same single `ADMIN` account.
2. **The schema-derived context naming is already proven here.** `ROAD_CTX_ROAD_CAL_SCHEMA` and
   `ROAD_CTX_ROAD_KIT_DEV` coexist on this database, each owned by its own schema, both using
   `ROAD_CTX_PKG`. That is the fix from the incident where road-cal and road-kit broke each other,
   working in production.
3. **ROAD Blogger's context name will be exactly 30 characters** — `ROAD_CTX_ROAD_BLOGGER_FREE_DEV`,
   against Oracle's 30-character namespace limit, with zero headroom. It fits, and
   `road_ctx_pkg.namespace` applies `substr(..., 1, 30)` so nothing errors. But any longer schema
   name would be silently truncated, and two schemas sharing the first 30 characters would collide
   on one namespace — reproducing the original incident by a different route. Because finding 1
   means every future ROAD application also lands on this database, that is a **standing** naming
   constraint, not a one-off: a ROAD schema name must stay within 21 characters. Worth an explicit
   check in phase 2 rather than a discovery later.

Granting `CREATE ANY CONTEXT` was judged acceptable because all three sibling schemas on this
database already hold it, so it establishes no new precedent
(`logs/admin/runs/20260821_125322_context-survey_19422.log`).

*Original requirement, for reference:*

ROAD Blogger's schema user is missing four privileges the model needs. Compare
`db/admin/create-road-blogger-free-dev-user.sql` against
`road-cal/admin/grant-schema-privileges.sql`:

| Privilege | Needed for | Note |
|---|---|---|
| `CREATE ANY CONTEXT` | `65_contexts.sql` | Oracle has no schema-scoped equivalent. Broad by necessity, not by choice. |
| `DROP ANY CONTEXT` | the teardown script | |
| `CREATE ASSERTION` | `96_assertions.sql` | Deliberately **not** `CREATE ANY ASSERTION` — the schema constrains its own tables only. |
| `CREATE SYNONYM` | `30_synonyms.sql` | Already in the deploy chain; confirm it works. |

These must be granted from an account with the authority to grant them — the `ADMIN` account on the
Autonomous Database, reached through the `road_blogger_free_admin` saved connection.

**Done when:** the grants are in place and `select * from session_privs` on the schema user shows
them. ✅

**Note on running admin scripts.** `config/connections.conf` deliberately maps only `dev`, `test`
and `prod`. Admin-account work was run through `bin/run-sql.sh` with `SQL_RUNNER_CONFIG` pointed at
a temporary config mapping `admin=road_blogger_free_admin`, so the run was still logged and recorded
in db-history without an admin connection becoming a routine target in the project config. Logs land
under `logs/admin/runs/`.

### 0b. Auth0 configuration — **COMPLETE 2026-08-21**

Sections 1–8 of `planning/auth0-manual-setup.md` are done and verified by real sign-ins from both
users, using a hand-built authorisation request. Sections 9–10 (the test login and the throwaway
API) belong to phase 8 and are deliberately not done yet.

**Verified — RBAC filtering genuinely works.** The browser application requested all three
permissions on both sign-ins; Auth0 returned different lists:

| Signed in as | `scope` claim returned |
|---|---|
| ADMIN | `openid profile email session.me.read blog.api road.admin.rw` |
| USER | `openid profile email session.me.read blog.api` |

This was the one thing that could have silently not worked, and an ADMIN-only test could not have
detected it — a filtered list and an echoed list look identical when the person holds everything.

**The claim ORDS reads is populated.** Tokens carry both a `scope` string and a `permissions`
array. ORDS reads `scope`; the design needs no adjustment.

**Subjects for phase 2** — Auth0 user IDs, opaque identifiers rather than secrets:

| Role | Subject | Destined for |
|---|---|---|
| ADMIN | `auth0\|6a8843653869644410786a7f` | `road_config.bootstrap_admin_subject` |
| USER | `auth0\|6a88431171baa901b09663fb` | `road_config.blog.viewer_subject` |

*Phase 2 decision:* whether these belong in committed SQL, or should be rendered from the
environment like the auth config. They are not credentials, but they are per-environment values,
and `spec-patch-01` §3.2's whole point is that per-environment values in committed deploy scripts
are how road-cal's outage happened. Lean towards rendering them.

**Three observations worth carrying forward:**

1. **`aud` is a list, not a single string** — the API identifier plus Auth0's userinfo address,
   because `openid` is requested. Quorate's notes record this as a known quirk, and Quorate runs
   against ORDS successfully with an array audience, so ORDS handles it. First thing to suspect if
   phase 1 produces an unexplained 401.
2. **A Quorate claim appears in ROAD Blogger's tokens.** Both payloads carry
   `"https://quorate/email"`. An Auth0 Action is running tenant-wide and adding Quorate's custom
   claim to every token the tenant issues. Harmless, and useful — a standard Auth0 access token
   carries no email, and `road_principals.email` has nowhere else to come from. But it is a
   Quorate-named claim in another application's token; if phase 2 reads it, that coupling must be
   deliberate and documented rather than accidental.
3. **Token lifetime is 24 hours**, Auth0's default. Long for an administrative API. Worth
   shortening on the API's settings; not blocking.

**One step was missing from the instructions** and has been added as §5a: an application must be
explicitly authorised against an API before it may request tokens for it. Without it, sign-in fails
before the login screen with `Client "<id>" is not authorized to access resource server`. Creating
the API and creating the application does not connect them.

*Original requirement, for reference — it produces five values needed by later phases:*

- the SPA application's Client ID
- the ADMIN user's Auth0 ID
- the USER user's Auth0 ID
- the API identifier, confirmed as entered
- confirmation that RBAC and "Add Permissions in the Access Token" are switched on

**Done when:** signing in at Auth0 as the ADMIN user and inspecting the resulting token shows
`session.me.read`, `blog.api` and `road.admin.rw` in the scope, and the USER's token shows only the
first two.

### 0c. Decisions to close

- Accept the phase 1 outage, or bundle phases 1 and 5? (§0.3)
- Is the wrong-issuer test gap acceptable? (spec patch §12.2)
- Do development and production share one Auth0 API? (spec patch §12.3)

---

## Phase 1 — ORDS trusts Auth0 — **COMPLETE 2026-08-21**

Deployed to `dev` and verified end to end with a real Auth0 sign-in.

| Check | Result |
|---|---|
| JWT profile registered; issuer, audience and key address read back correctly | ✅ |
| `blog.api` privilege exists over `/admin/*`, empty roles array | ✅ |
| Old `admin.privilege` with the `SQL Developer` ORDS role removed | ✅ |
| Four protected endpoints, no token | 401 |
| Protected endpoint, malformed token | 401 |
| **Four protected endpoints with a real Auth0 ADMIN token** | **200, returning real data** |
| Public endpoints — admin page assets, `search`, `subscribe` | reachable, not 401 |
| `privileges.create.sql` re-run a second time | clean, idempotent |

**Deviations from the plan as written:**

- **Only `blog.api` was defined**, not all three privileges. `session.me.read` and `road.admin.rw`
  protect `/session/*` and `/access/*`, which do not exist until phases 3 and 4. A privilege
  pattern over a non-existent path protects nothing, so each is now defined alongside the module it
  guards — which also matches road-cal's layout.
- **The privilege moved out of `module.create.sql`** into `api/modules/admin/privileges.create.sql`,
  with a matching `privileges.drop.sql`. road-cal separates these per module; road-blogger had it
  inline. `90_rest.sql` runs privileges after modules.
- **`ords.enable_schema` is deliberately absent from the template**, unlike road-cal's. db-history
  records two prior `00_full` failures with `ORA-20049 Cannot alter the url mapping while the schema
  is enabled` (20260529_122219, 20260601_120600). The schema is already enabled as `roadblogdev` by
  the bootstrap script and must not be re-enabled by the deploy chain.
- **`deploy/create/80_standalone.sql` deleted**, superseded by the template and its generated
  output. Nothing referenced it. `deploy/drop/80_standalone.sql` remains and now also removes the
  JWT profile.

**One failed run is in db-history and is not a real defect.** Run 20260821_143448
(`privileges.create.sql`) exited non-zero on `ORA-00904: "P"."PRIVILEGE_NAME": invalid identifier`.
The ORDS view column is `NAME`, not `PRIVILEGE_NAME`, and the error was in the trailing verification
query only — the three privilege operations ahead of it had already committed. Column fixed and
re-run clean at 20260821_143606.

**Social login was considered and declined 2026-08-21.** Supporting "sign up with email, or
continue with Google or Apple" is Auth0 configuration on the surface, but underneath it means one
person holding several subjects and therefore several principals — a case `ROAD_PRINCIPALS` does not
cover, since it anticipates several *issuers* rather than several *connections per person*. Not
pursued: road-blogger has two hand-created users and no signup journey. Recorded as a framework gap
in `road-kit/planning/identity-model-gaps.md` §1, where it belongs.

**Not yet proven, and deliberately left to phase 8.** These checks confirm that a token with
`blog.api` is admitted and that no token is refused. They do **not** prove ORDS is matching the
scope rather than merely accepting any valid Auth0 token — that needs a token deliberately lacking
`blog.api`, which is the conformance suite's job.

*Original plan for this phase:*

**Files:** `deploy/create/80_standalone.sql.tmpl` (new), `bin/render-auth-config.sh` (new, adapted
from road-cal), `api/modules/admin/module.create.sql` (edit), `.env.example` (edit).

1. Create `80_standalone.sql.tmpl` carrying the existing scheduler-job call plus an
   `ORDS_SECURITY.CREATE_JWT_PROFILE` block with placeholders for issuer, audience and key address.
   Copy the call shape from `Quorate/db/11_jwt_and_privilege.sql` — **not** from `06` or `08`, which
   use package names that were wrong for ORDS 26.1.
2. Port `bin/render-auth-config.sh`. Simpler than road-cal's: Auth0's key address does not vary by
   database, so only the tenant values are substituted. Keep the refusal-on-unsubstituted-placeholder
   check.
3. Replace the admin privilege. Remove `l_roles(1) := 'SQL Developer'` — see spec patch §6.2 for why
   it would refuse every valid token. Define three privileges with empty role arrays:

   | Privilege | Patterns |
   |---|---|
   | `blog.api` | `/admin/*` |
   | `session.me.read` | `/session/*` |
   | `road.admin.rw` | `/access/*` |

   **Note the path choice.** road-cal puts role administration at `/api/v1/admin/`, but
   road-blogger's `/admin/` is already taken by GDPR and reports. Role administration therefore goes
   at `/access/`, keeping the two privilege patterns non-overlapping. Only the base path differs from
   road-cal; the handlers are unchanged.
4. Remove `ROAD_ADMIN_USERNAME` / `ROAD_ADMIN_PASSWORD` from `.env.example`. They belong to the
   first-party-auth model being retired.

**Verify:** `/admin/status` without a token returns 401 (unchanged). With an Auth0 ADMIN token it
returns 200. Public endpoints — subscribe, unsubscribe, analytics, search — are unaffected; confirm
with the existing endpoint tests.

**Expected fallout:** the admin page is now broken (§0.3).

---

## Phase 2 — Identity, session context and the 403 contract — **COMPLETE 2026-08-21**

| Check | Result |
|---|---|
| Seven tables installed with their foreign keys | ✅ |
| `ROAD_CTX_PKG`, `ERROR_API` and both test packages compiled | VALID |
| Invalid objects anywhere in the schema | none |
| Application context created | `ROAD_CTX_ROAD_BLOGGER_FREE_DEV` — exactly 30 characters, as predicted in phase 0a |
| Both assertions | ENABLED |
| Seed: 4 roles, 9 permissions, bootstrap principal | ✅ |
| **`error_api_test.run_all`** | **7 passed, 0 failed** |
| **`road_ctx_pkg_test.run_all`** | **13 tests passed** |
| **Real Auth0 subject resolves through `begin_request`** | principal 1, 9 effective permissions |
| Context fails closed after `end_request` | ✅ |

**The two test packages ran unmodified.** That is the phase's real result: road-kit's own tests,
ported without a single edit, pass against ROAD Blogger. Editing them to pass would have proved
nothing.

### Findings

**1. `10_tables.sql` is create-only, and its failure was partial.** Run 20260821_144740 created all
seven framework tables and then failed with `ORA-00955` on the pre-existing `app_config` — so the
"failure" had already done the work. A failed script that partially succeeded leaves a state nobody
has written down; the next script then fails for a second, unrelated reason, which is what happened
at 20260821_144922. `db/setup/install_road_identity.sql` is the migration path for an existing
schema; `00_full.sql` covers a rebuild from empty.

**2. `auto_provision_principals = Y` admits any subject the issuer authenticates.** Confirmed
empirically: `begin_request` with a made-up subject returned true and committed a principal in an
autonomous transaction. That is the setting working as designed, not a defect — but see §Open
decisions below, because the Auth0 tenant is shared with Quorate.

**3. `ORA-12860: deadlock detected while waiting for a sibling row lock`** when deleting a
`road_principal_roles` row and its parent `road_principals` row **in one transaction**.
Reproducible twice; each delete succeeds alone with a commit between them.

> **Root cause found in phase 8, 2026-08-21.** It is **parallel DML**, which Autonomous Database
> enables by default. The full error there read `ORA-12801: error signaled in parallel query server
> P002`, which this occurrence did not surface. Statements that both READ and WRITE the same table —
> a `NOT EXISTS` guard, or a delete whose parent is read by a foreign key — deadlock against
> themselves.
>
> `db/config/road_rbac.seed.dev.sql` opens with `alter session disable parallel dml;` and inherits
> that line from road-kit, whose comment explains exactly this. The scripts that failed did not.
> **The workaround used here — committing between statements — was treating a symptom.** The fix is
> one line at the top of any script doing guarded DML on these tables.

**4. `error_api` carries a road-cal error code.** `-20003 AGENDA_LOCKED` reached road-kit through
the spec-patch-06 backport and means nothing in a blog. Kept so `error_api_test` needs no
divergence, and recorded for the phase 10 backport note. Its comment cited
`calendar-app-design-outline.md`, which exists only in road-cal — that citation was repointed rather
than carried over, since a reference resolving nowhere is what road-cal's own Provenance section
exists to prevent.

### Deviation from the plan

The default role carries **`session.read`, not nothing.** The spec said an empty default role; that
was wrong. Without `session.read` a signed-in person cannot read their own identity and the React
session context fails on every page. road-cal grants it to `user` for the same reason. It is not an
application permission — the three `blog.*` operations start granted to nobody but the
administrator, which is what the design actually requires.

*Original plan for this phase:*

## Phase 2 — Identity, session context and the 403 contract

The largest port. All from road-cal, unmodified except where noted.

**Tables** (`db/tables/`, add to `deploy/create/10_tables.sql`): `road_principals`, `road_roles`,
`road_permissions`, `road_role_permissions`, `road_principal_roles`, `road_config` — create and drop
scripts for each.

**Not ported:** `road_api_log` and `road_audit_api`. They belong to road-cal's concurrency work, and
`road_admin_api` has no dependency on them (verified).

**Context** (`deploy/create/65_contexts.sql`, new stage in `00_full.sql`): copy verbatim. The
namespace must stay **derived from the schema** — `ROAD_CTX_` plus the schema name — not fixed.
Application contexts are database-global; a fixed name means the second ROAD application on a
database silently re-points the namespace and breaks the first. road-cal and road-kit discovered
this by breaking each other.

**Packages:** `road_ctx_pkg` (spec and body), `error_api` (spec and body), plus their `_test`
packages. `error_api` maps `-20403` to HTTP 403 with the `FORBIDDEN` string; `road_ctx_pkg` raises
that code from `require_permission`.

**Seed** (`deploy/create/95_data.sql`): port road-kit's framework block — the reserved `road.*` roles
and permissions, `default_principal_role`, `auto_provision_principals`, `bootstrap_admin_subject` —
then add a ROAD Blogger block defining:

| Role | Permissions |
|---|---|
| `blog.admin` | all of the below |
| `user` (default, no permissions) | none |

| Permission | Gates |
|---|---|
| `blog.reports.read` | status and reports |
| `blog.subscriber.read` | GDPR consent and export |
| `blog.subscriber.erase` | GDPR erase |

Set `auto_provision_principals` to `Y` and `bootstrap_admin_subject` to the ADMIN's Auth0 ID from
phase 0. **road-kit's bootstrap block grants the reserved `road.system_admin` role only** — an
application-level block is additionally needed to grant `blog.admin`.

**Assertions** (`deploy/create/96_assertions.sql`): port. Runs after the seed, and validates it.

**Verify:** `road_ctx_pkg_test` and `error_api_test` pass. A fresh drop-and-create of the dev schema
completes cleanly.

---

## Phase 3 — `/session/me/` — **COMPLETE 2026-08-21**

`GET /session/me/` with a real Auth0 ADMIN token returns 200 and:

```json
{ "principal": "auth0|6a8843653869644410786a7f",
  "issuer": "https://dev-w22pb5hyqzah8s5o.uk.auth0.com/",
  "audience": "https://api.roadblogger.simongriffiths.io",
  "scope": null,
  "principal_id": 1,
  "roles": ["blog.admin", "road.system_admin", "user"],
  "permissions": ["blog.reports.read", "blog.subscriber.erase", "blog.subscriber.read",
                  "road.permission.define", "road.role.compose", "road.role.define",
                  "road.role.grant", "road.role.revoke", "session.read"] }
```

**That single response is the proof this whole exercise set out to obtain.** An identity minted by
Auth0, validated by ORDS, resolved to a row in `ROAD_PRINCIPALS`, and expanded into roles and
permissions by road-cal's unmodified `road_ctx_pkg` — with the scaffold never installed.

Also verified: 401 with no token, 401 with a malformed token.

### `SESSION_API` did not port cleanly — correcting the specification

`spec-patch-01` §3.3 lists `SESSION_API` as untouched. **That is wrong**, and it is the one package
genuinely coupled to the scaffold. Two independent problems:

**1. It read `JWT_SCAFFOLD_CONFIG`** for issuer, audience and scope — a table ROAD Blogger
deliberately does not have.

- *Issuer and audience* now come from `USER_ORDS_JWT_PROFILE`, deliberately the same source
  `road_ctx_pkg.resolve_issuer` uses. Two sources would drift, and the symptom would be a session
  reporting one issuer while matching principals against another.
- *Scope* now returns **null, permanently, and that is correct rather than unfinished.* Under the
  scaffold, scope was a stored column: one list issued to everyone, so the database could read back
  what it had handed out. Under Auth0 it is a per-token claim that varies by role — proven in phase
  0b — and ORDS exposes only `:current_user` to PL/SQL. Returning a stored value would report a
  scope the caller may not hold. A client needing its own scopes already has the token.

**2. `normalize_principal` applied `upper(trim(...))`.** Safe for scaffold subjects `ADMIN`,
`USER1`, `USER2`. Wrong for Auth0: `auth0|6a8843653869644410786a7f` would become
`AUTH0|6A8843653869644410786A7F`, matching no principal. Nothing currently resolves through that
function — `begin_request` takes `:current_user` directly — so it would have corrupted only the
reported value. Fixed anyway: a function named `get_principal` returning something that is not the
principal is a trap for whoever uses it next.

**For the phase 10 backport note:** these are the only two places the provider swap was not
transparent. Both are in one package, both are small, and neither touches the authorisation model.
That is a stronger result for the framework than "everything ported unchanged" would have been,
because it is specific about where the seam actually is.

### Other deviations

- Module named `session` at base path `/session/`, not `hello_api.session` at `/api/v1/session/`.
- `ords.enable_schema` removed, as in phase 1, for the ORA-20049 reason.
- Privilege pattern is `/session/*`, not road-kit's narrower `/session/me/*`. Nothing under
  `/session/` should ever be public, and a narrower pattern would silently leave a future sibling
  endpoint unguarded.

### `auto_provision_principals` set to N

Done before this endpoint deployed, via `db/setup/set_auto_provision_off.sql` — `/session/me/` is
the first endpoint to call `begin_request` and therefore the first that could have provisioned
anyone. The seed source now writes `N` too, but its `NOT EXISTS` guards would never have corrected
the existing row, which is why the separate script exists.

Consequence to be aware of: the USER Auth0 account has never been seeded as a principal, so it will
now be **refused** at `/session/me/` — 401 from inside the handler, on a perfectly valid token.
That is fail-closed working as designed, and it is the state until a principal is created for it.

*Original plan for this phase:*

## Phase 3 — `/session/me/`

**Files:** `db/package_specs|bodies/session_api.*`, `api/modules/session/` (new).

Port road-cal's session module. Base path `/session/`, protected by `session.me.read`. Returns the
principal ID, roles and effective permissions, resolved through `road_ctx_pkg.begin_request`.

Keep road-cal's `q'~ ~'` quoting in the handler source. Its comment explains why: the body contains
`json('[]')`, and `]'` terminates a `q'[ ]'` literal, producing an error message pointing at a
completely different line.

**Verify — this is the moment the swap is proven.** Sign in as the ADMIN, call `/session/me/`, and
confirm it returns the seeded principal with `blog.admin` and its three permissions. Identity has
travelled from Auth0 through ORDS into `ROAD_PRINCIPALS` without `road_ctx_pkg` being modified.

---

## Phase 4 — Role administration API — **COMPLETE 2026-08-21**

| Check | Result |
|---|---|
| `road_admin_api_test.run_all`, unmodified | **22 passed, 0 failed** |
| Framework tests now passing across phases 2–4 | **42** (7 + 13 + 22) |
| Test suite left the schema clean | only principals 1 and 8, four seeded roles |
| Four `/access/` endpoints, no token or a bad one | 401 |
| `GET /access/roles/`, `/permissions/`, `/principals/` with an ADMIN token | 200 |
| **Define a role, compose a permission onto it, grant it to a principal — all over HTTP** | 201 / 200 / 200 |
| The grant took effect | principal 8 gained `blog.reports.read`, and only that |

**The requirement, demonstrated end to end.** With no SQL, as the administrator:

```
POST /access/roles/                          -> 201  blog.viewer defined
POST /access/roles/blog.viewer/permissions/  -> 200  blog.reports.read attached
POST /access/principals/8/roles/             -> 200  {"granted": true, "granted_by": 1}
```

and principal 8 moved from `session.read` alone to `session.read` + `blog.reports.read`. That is
"within the database, ids are mapped to fine-grained privileges, managed by the ADMIN user inside
the application" — working, before any screen exists.

Note `granted_by: 1`. It is read from the session context, never from the request body, and
`test_granted_by_ignores_request_body` in the suite is what holds that.

### The ORDS gate is real here, and in road-kit it is not

road-kit's own `api/modules/admin/privileges.create.sql` says of this privilege:

> The scaffold issues IDENTICAL scopes to every user, so every signed-in caller carries
> road.admin.rw and ORDS admits them all... the ORDS privilege is currently decorative and the
> permission check is what holds. **It becomes meaningful once road-kit is the issuer and can mint
> per-principal scopes.**

ROAD Blogger is the first ROAD application to satisfy that condition. Auth0 mints per-principal
scopes — proven in phase 0b, where an ADMIN token carried `road.admin.rw` and a USER token did not
from the same request. So an ordinary user is refused at the ORDS boundary, before any PL/SQL runs.

The ported file says so explicitly, because a reader arriving from road-kit would otherwise believe
the opposite. `require_permission` stays regardless: two gates answering two different questions,
and the second also holds for a caller that is not an ORDS handler.

**This is a finding for road-kit**, not just a note here: the framework has a control it has never
been able to exercise. Phase 10's backport note should say so.

### Deviations

- **Module named `access` at `/access/`**, not road-kit's `admin` at `/api/v1/admin/`. ROAD Blogger
  already has an `admin` module at `/admin/` serving GDPR and reports. This is not cosmetic:
  overlapping privilege patterns would make it ambiguous which gate applies to which address.
  `/access/` and `/admin/` are disjoint, so `blog.api` and `road.admin.rw` cannot collide.
- Ported from **road-kit, not road-cal** — road-cal's copy carries `POST /admin/purge/`, a calendar
  operation.
- `ords.enable_schema` absent, as in phases 1 and 3.

### Both gates proven, with one gap found

The ordinary user's token was tested against every surface:

| Called with the USER token | Result | Why |
|---|---|---|
| `/access/roles/`, `/principals/`, `/principals/1/roles/` | **401** | token has no `road.admin.rw` — refused by ORDS, no PL/SQL runs |
| `/session/me/` | 200 | `session.me.read` held |
| `/admin/status`, `/admin/reports/*` | 200 | `blog.api` held |

`/session/me/` returned `principal_id: 8`, roles `['blog.viewer', 'user']`, permissions
`['blog.reports.read', 'session.read']` — the grant made over HTTP minutes earlier, visible to the
person it was granted to. Coarse Auth0 split and fine-grained database model, both live.

**The gap: `/admin/gdpr/*` is reachable by the ordinary user right now.**

```
GET /admin/gdpr/consent?email=... with the USER token  ->  200
{"error":"No subscriber record found for this email."}
```

That is the endpoint *executing*, not refusing. With a real address it would return that
subscriber's consent record.

The cause is structural and was always implied by the plan, but it had not been stated:
`blog.api` covers **all** of `/admin/*`, the ordinary user must hold `blog.api` to read reports,
and **no handler calls `require_permission` yet** — that is phase 9. So between phase 1 and phase 9
the only gate on the GDPR endpoints is "is signed in at all".

Severity today is low: dev, two accounts, both Simon's, and the endpoint needs a real subscriber
address. But it persists through phases 5–8, which is several days of React work, and
`/admin/gdpr/erase` is irreversible.

**Decision 2026-08-21: accepted, plan order held.** The database holds test data only — there are no
live subscriber records to expose — so the gap costs nothing in this environment, and bringing the
handlers forward would bend §0.2's ordering principle for no real gain. Phase 9 closes it.

**Condition on that decision, which the decision depends on:** it holds only while the data is
disposable. Before ROAD Blogger carries a real subscriber, phase 9 must be done — or the GDPR
handlers brought forward. This gap is the reason phase 9 cannot be deferred past first live use.

### Live state to be aware of

`blog.viewer` and its grant to principal 8 were created **through the API during verification**, not
by the seed. That is deliberate and correct — role composition is a data change, not a release, which
is the whole point of the model. But it means a rebuild from empty would not recreate them:
principal 8 would return to holding `user` alone. Runtime data behaving like runtime data, worth
knowing rather than rediscovering.

*Original plan for this phase:*

## Phase 4 — Role administration API

**Files:** `db/package_specs|bodies/road_admin_api.*` and its `_test` package, `api/modules/access/`.

Port all ten operations: list and define roles, list permissions, attach and detach a permission to
a role, list principals, list one principal's roles, grant a role, revoke a role, and the deploy-time
`grant_all_app_permissions`.

Port road-cal's eight endpoint patterns unchanged, at base path `/access/` rather than
`/api/v1/admin/`.

Authorisation stays inside the package, not only in the handler — a second caller that is not an
ORDS handler must not reach a privileged operation by not being an ORDS handler.

**Verify:** `road_admin_api_test` passes. With an ADMIN token, grant a role to the USER principal
over HTTP and see it in `/session/me/` on that user's next call. With a USER token, the same request
returns 403.

---

## Phase 5 — React sign-in — **COMPLETE 2026-08-21**

Confirmed working by Simon in Safari and Chrome. **The phase 1 outage is over** — the admin page
signs in through Auth0 and loads its reports again.

| Check | Result |
|---|---|
| `@auth0/auth0-react` 2.24.1 installed, TypeScript build clean | ✅ |
| Visiting `/` with no session | redirected to `/login` by the route guard |
| Console errors on load | none |
| "Sign in" redirects to Auth0, naming the application | ✅ |
| Signed in, statistics load | ✅ |
| Session survives a page reload and a browser restart | ✅ |
| Sign out returns to a real password prompt | ✅ |

### Structural decision: the token bridge

`api/client.ts` is a plain module and cannot call a React hook, but it needs a token per request.
Rather than have it import Auth0, `main.tsx` registers a token-getter into the client once inside
the provider tree. The result:

- `AuthContext` is the **only** file that imports `useAuth0`
- `client.ts` knows nothing about React or Auth0 — it calls a function that returns a token
- **`StatsPage.tsx` was not modified.** It still calls `apiRequest` exactly as before and now gets
  an authenticated one.

That is `authentication-spec-v1.md` §5.5 satisfied in the client, and it is what makes "one
application contract, two providers" true above the database as well as below it.

Environment variables are typed in `vite-env.d.ts`, so a missing `VITE_AUTH0_AUDIENCE` is a build
error rather than an `undefined` reaching Auth0 and returning as an unexplained 401.

### A gap found in use: no way to sign out

Sign-in was built and **sign-out was not wired to anything** — `signOut` existed in `AuthContext`
with no control calling it. That made the two-account model unusable in practice: there was no way
to move between the administrator and ordinary accounts except by clearing browser data.

Surfaced by Simon noticing Safari stayed signed in across a browser restart while a fresh Chrome
profile prompted normally. That behaviour is correct, and understanding why explains the fix.
**Two independent sessions exist:**

| Session | Lives on | Effect |
|---|---|---|
| Auth0 session | cookie on the Auth0 tenant domain | Auth0 issues a code without prompting |
| Application session | refresh token in `localStorage` on the ORDS origin | no redirect needed at all |

Safari had both; a clean Chrome profile had neither. The hand-built test links throughout phases
0b–4 always prompted only because they carried `prompt=login`; the application deliberately does
not, because staying signed in is the point.

Two controls added:

- **Sign out** ends *both* sessions, redirecting through Auth0's logout endpoint. Clearing only the
  local token would leave Auth0 still recognising the person, so the next sign-in would silently
  return the same account and look like the sign-out had failed.
- **Switch account** calls `loginWithRedirect` with `prompt: 'login'`, forcing Auth0 to ask even
  though it knows. This is the only way to move between the two accounts.

### Consequences of the shared tenant, now visible

**The Auth0 session is per-tenant, not per-application.** Signing into ROAD Blogger creates a
session Quorate will also use silently, for a person who has access to both. Genuine single sign-on,
and a direct consequence of the Q1 decision to reuse Quorate's tenant. Not a defect; worth knowing.

**Three independent lifetimes now govern a session**, all configurable and none currently reviewed
together:

| Lifetime | Current | Set in |
|---|---|---|
| Access token | 24 hours | Auth0 → APIs → this API |
| Refresh token | rotating, absolute expiry set | Auth0 → application settings |
| Auth0 session | tenant default | Auth0 → Tenant Settings → Login Session Management |

The 24-hour access token is the outstanding one, first flagged in phase 0b. Long for an
administrative API, and cheap to shorten now that refresh tokens rotate. Note that
`p_allowed_age` in `80_standalone.sql.tmpl` must be shortened with it, never separately.

*Original plan for this phase:*

## Phase 5 — React sign-in

**Files:** `blog_admin/package.json`, `src/config/auth0.ts` (new), `src/main.tsx`,
`src/context/AuthContext.tsx` (new), `src/components/RequireAuth.tsx` (new),
`src/pages/LoginPage.tsx` (new), `src/api/client.ts`, `.env.development|test|production`.

1. Add `@auth0/auth0-react`.
2. Configure with `cacheLocation: 'localstorage'` and `useRefreshTokens: true`, per the decision
   recorded in spec patch §12.1. Request scope
   `openid profile email session.me.read blog.api road.admin.rw`.
3. Wrap the app in `Auth0Provider`. Add `/login` and `/callback` routes. The UI module already
   returns `index.html` for any extensionless path, so the callback address needs no ORDS change —
   confirm rather than assume.
4. `AuthContext` wraps the Auth0 hook so that no feature component imports Auth0 directly. This is
   what `authentication-spec-v1.md` §5.5 requires and is what makes the provider swappable.
5. `client.ts` attaches the bearer token and centralises the 401 response: clear the session and
   redirect to sign-in, with no error banner for the 401 itself.

**Verify:** sign in as the ADMIN through the Auth0 redirect and land back on a working statistics
page. The phase 1 outage is over.

---

## Phase 6 — Session and permission awareness in React — **COMPLETE 2026-08-21**

Ported from road-cal: `SessionContext`, `useSession`, `RequirePermission`, `api/session.ts` and
`types/session.ts`. Confirmed working by Simon.

**Made visible rather than left invisible.** The header now shows the signed-in principal's database
roles beside their name — `blog.admin`, `road.system_admin`, `user` for the administrator;
`blog.viewer`, `user` for the ordinary account. Those come from `/session/me/`, so they are the
**database's** answer about what a person may do, not the token's.

That is not decoration. With two accounts for one person, "which am I in?" is not obvious from a
name, and acting in the wrong one is the mistake the two-account model exists to prevent. It also
gives the phase something observable to verify; a layer with no visible effect cannot be shown to
work.

### Two changes from road-cal's version

1. **Waits on `isAuthenticated`** from AuthContext rather than checking for a stored token. Under
   Auth0 the SDK owns the token and there is nothing in `sessionStorage` to look at.
2. **Reloads when the signed-in person changes.** road-cal cannot switch accounts, so its version
   loads once. ROAD Blogger has two accounts and a Switch account control, and a stale identity
   after switching would show the wrong permissions.

### The refresh loop, and what caused it

First deploy of this phase put the admin page into an infinite reload. The cause was mine and is
worth recording precisely, because it is a trap rather than a typo.

`TokenBridge` registered the API client's token getter in a `useEffect`. **React runs child effects
before parent effects.** So `SessionProvider` — its child — fired `/session/me/` before the getter
existed, the request went out with no `Authorization` header, ORDS answered 401, and the client's
401 handler did a full-page redirect. Everything remounted and did it again.

The comment in `main.tsx` at the time read *"Inside TokenBridge: SessionProvider calls the API,
which needs a token"* — reasoning about **nesting** order, which runs parent-to-child, while effects
run the other way.

**Two fixes, and the second matters more than the first:**

- *The cause.* The getter is registered during **render**, not in an effect. Render runs
  parent-before-child, so it exists before any child can render, let alone fetch. Assigning a module
  variable during render is a side effect, but an idempotent one with no state and no subscription,
  and correctness here depends on ordering that effects invert.
- *The failure mode.* The 401 handler now redirects at most once in five seconds, recorded in
  `sessionStorage` rather than a module variable — module state resets on every page load, and it is
  precisely across reloads that the loop occurs. Any future early-401 now yields one redirect and
  then a visible error instead of a page that thrashes silently. The bug fixed above was one way
  in; there will be others.

Recorded for the backport in `road-kit/planning/road-stack-build-lessons.md`.

### Not used to hide anything yet, deliberately

`RequirePermission` is convenience, not a control — road-cal's own comment says so and it is kept.
Hiding a button protects nothing; the server checks regardless. For the report endpoints that
server-side check does not exist until phase 9, so using it to hide something now would make the UI
gate the *only* gate. It waits for phase 7's screens, which sit behind `road.admin.rw` at the ORDS
boundary as well.

*Original plan for this phase:*

## Phase 6 — Session and permission awareness in React

**Files:** `src/context/SessionContext.tsx`, `src/hooks/useSession.ts`,
`src/components/RequirePermission.tsx`, `src/api/session.ts` — all ported from road-cal.

`SessionContext` reads `/session/me/` once and exposes `can(permission)`. It must fail closed on
every uncertain state — no identity yet, a failed fetch, a response without a permissions array.

`RequirePermission` is **convenience, not a control**. Every endpoint behind it checks
`require_permission` on the server regardless.

**Verify:** signed in as the USER, `can('blog.subscriber.erase')` is false.

---

## Phase 7 — React administration screens — **COMPLETE 2026-08-21**

Ported from road-cal: `admin/api.ts`, `permissions.ts`, `permissions.test.ts`, `types.ts`, five
components, `Admin.module.css`, and `components/common/Dialog`. Confirmed on screen — the header
shows the administrator's role pills and the tab row carries an **Administration** tab.

| Check | Result |
|---|---|
| `permissions.test.ts`, unmodified | **38 passed** |
| Framework tests now passing, PL/SQL and TypeScript | **80** (42 + 38) |
| TypeScript build | clean |
| Deep link to `/access/principals` while signed out | sign-in page, no loop |
| Console errors | none |

`npm test` now exists in `blog_admin`; it did not before. Without a test runner,
`permissions.test.ts` would have been 322 lines of dead file.

### Adaptations

- **API paths** `/api/v1/admin/` → `/access/`, following phase 4.
- **UI routes** `/admin/…` → `/access/…`. road-blogger has a real `/admin/` API for GDPR and
  reports, and two meanings of `/admin/` in one application is a trap for the next reader.
- **Two new dependencies**: `@radix-ui/react-dialog`, which road-cal's `Dialog` needs, and `vitest`
  as a dev dependency so the ported tests actually run.

### Gating: the permission, not the scope

The Administration link and route are gated on **`road.role.grant`** — the database permission — not
on `road.admin.rw`, the Auth0 scope. They are different things: the scope gets a request past ORDS,
the permission is what the endpoints check. Gating the UI on the scope would show the screens to
someone the server then refuses.

Four gates now sit on this surface, and only the last two are controls:

| Gate | Kind |
|---|---|
| Link hidden without the permission | courtesy |
| Route guarded by `RequirePermission` | courtesy |
| ORDS refuses `/access/*` without `road.admin.rw` | control |
| `require_permission` on each operation | control |

The ported comments say so, and that wording was kept deliberately.

### A wrong diagnosis, stopped before it did damage

The change appeared not to take effect on first look. Server-side evidence was checked and was
correct — `index.html` updated, pointing at a bundle that provably contained the new code — so
**browser caching was proposed**, supported by the response carrying no `Cache-Control`, `ETag` or
`Last-Modified` at all.

That was wrong. The changes had loaded all along; the difference on screen is small and had simply
not been noticed. Work had already begun on converting the UI module's media handlers to PL/SQL to
add cache headers — a change to the code that serves the **entire** application — and was stopped by
Simon before any edit was made.

Two things worth keeping from it:

1. **The absence of cache headers is real**, and remains true. It has caused no problem, so it is
   not being fixed. Recorded here so that if stale assets ever *are* served, the cause is already
   documented rather than rediscovered.
2. **The instinct to fix was premature.** Every previous change had appeared immediately, which
   Simon pointed out and which should have weighed more heavily than it did. "Server is correct,
   therefore the client must be caching" skipped the cheaper explanation.

*Original plan for this phase:*

## Phase 7 — React administration screens

**Files:** `src/admin/api.ts`, `permissions.ts`, `permissions.test.ts`, `types.ts`, and
`src/admin/components/` — `AdminPage`, `RolesPanel`, `PrincipalsPanel`, `RolePermissionsDialog`,
`PrincipalRolesDialog`, `DefineRoleDialog` — plus `src/components/common/Dialog.tsx`. About 1,900
lines from road-cal.

Route the section behind `RequirePermission` for `road.role.grant`. Point `admin/api.ts` at
`/access/` instead of `/api/v1/admin/`.

**Verify — this is the phase that satisfies the requirement.** Signed in as the ADMIN, grant a
fine-grained privilege to the USER through the screen. Sign in as the USER and confirm the new
privilege is in effect. No deployment, no SQL.

---

## Phase 8 — Conformance suite and handler coverage — **COMPLETE 2026-08-21**

**Full endpoint suite green**, including every pre-existing test.

| Assertion | Result |
|---|---|
| Key document reachable, RS256, on the right tenant | PASS |
| Configured issuer matches, trailing slash included | PASS |
| No token / malformed / bad signature | 401 |
| Valid token | 200 |
| **Valid token missing the required scope** | **401** |
| Narrow token at `/access/roles/`, `/access/principals/` | 401 |
| Narrow token at `/admin/status` | 200 |
| Full token at `/access/roles/` | 200 |
| Wrong audience | SKIP — throwaway API not created |
| Wrong issuer | SKIP — not coverable, documented |

**The missing-scope row is the result this phase existed for.** Until now every check had used a
token that happened to carry the right scope, so nothing established that ORDS was matching scope at
all rather than admitting any validly-signed token for the audience. It is now proven and, more to
the point, automated: phase 4 proved it by hand, and a fact confirmed by hand once is not a fact a
suite protects.

The four role-separation rows together show both layers at once — the same token refused at
`/access/*` and admitted at `/admin/status`, which is what makes the refusal a statement about scope
rather than about a broken credential.

### The coverage check was itself broken

On first run it reported `admin: 0 handlers — PASS`. That module has **fourteen**. The grep was
case-sensitive for `ords.define_handler`; road-blogger's admin module predates the others and writes
`ORDS.DEFINE_HANDLER`. road-cal and road-kit use lower case throughout, so it never bit them.

Fourteen handlers went unexamined behind a green tick. **A coverage check that silently skips a
module is worse than no check, because it is trusted.** Now case-insensitive, and correctly failing
with the fourteen that phase 9 will wire — which is the worklist, written before the work, exactly
as §0.2 intends.

### A correction: two test applications, not one

Phase 0b reduced the planned three Auth0 applications to two, on the reasoning that *"a script can
request fewer permissions than it holds, so one test login covers both cases"*.

**That is false for this tenant, and was measured.** A client-credentials token requested with only
`session.me.read` and `blog.api` came back carrying `road.admin.rw` as well: Auth0 ignored the
narrowed request and issued everything the application held. The first run of the missing-scope
assertion therefore *passed nothing* while appearing to test the scope gate.

The three-application design was right. A second, deliberately narrow application is now §9a of the
setup document, and the argument originally dismissed is the correct one: that credential is
**incapable** of obtaining an administrative token however the test is written, whereas one
application plus a careful test depends on the test staying careful.

The runner now **refuses to run the scope assertions** if the viewer token turns out to carry
`road.admin.rw`, rather than reporting a pass that means nothing.

### Found in passing, unrelated

The analytics `Origin` allowlist is compared **case-sensitively**, and `APP_CONFIG.ALLOWED_ORIGINS`
holds the hostname in upper case. Browsers lower-case the host in the `Origin` header, so that entry
can never match a real visitor. Confirmed: lower-case 403, upper-case 204. Pre-existing, nothing to
do with the Auth0 work, raised as a separate task.

*Original plan for this phase:*

## Phase 8 — Conformance suite and handler coverage

**Deliberately before phase 9**, per §0.2.

**Files:** `bin/get-test-token.sh` (rewritten), `bin/check-handler-coverage.sh` (ported),
`test/endpoint/auth-config.endpoint.sh`, `test/endpoint/auth-conformance.endpoint.sh`,
`test/endpoint/role-separation.endpoint.sh`, `bin/run-endpoint-tests.sh` (edit).

1. Create one Auth0 machine-to-machine application (instructions in the manual setup document) so
   tests can obtain a token without a browser. **Seed a principal for it in `dev` and `test` only** —
   its ID is `<client_id>@clients`, which otherwise resolves to no principal and produces a
   confusing refusal from inside the handler on an otherwise valid token. Never seed it in
   production.
2. `auth-config.endpoint.sh`: read the key address the database actually holds and confirm it is
   Auth0's and returns a usable key. Do **not** reconstruct the address — a reconstructed value is
   compared to itself and passes against a live misconfiguration.
3. `auth-conformance.endpoint.sh`: the `authentication-spec-v1.md` §12 table. Wrong-audience tokens
   come from the throwaway second Auth0 API. Wrong-issuer is recorded as a **skipped row with its
   reasoning attached** — it is not testable within one tenant, and a locally-signed token would fail
   on signature first, passing for the wrong reason.
4. `role-separation.endpoint.sh`: ADMIN reaches `/access/*`; USER gets 403 from the database on a
   privilege they lack.
5. Port `check-handler-coverage.sh`, which finds protected handlers that never call `begin_request`.

**Verify:** the suite runs green, and the coverage check reports the handlers phase 9 must fix —
giving phase 9 a worklist written before the work.

---

## Phase 9 — Wire the handlers

**Files:** `api/modules/admin/module.create.sql`, `blog_admin/src/pages/StatsPage.tsx` (verify only).

1. The three GDPR handlers are already PL/SQL. Add `begin_request` and one `require_permission` each:
   `blog.subscriber.read` for consent and export, `blog.subscriber.erase` for erase.
2. Convert the ten report handlers from `SOURCE_TYPE_COLLECTION_FEED` to PL/SQL so they can call
   `require_permission('blog.reports.read')`. A collection feed is plain SQL with nowhere to put the
   call — road-cal hit this and converted `/session/me/` for the same reason.
3. Re-check `StatsPage.tsx` against each response. The collection wrapper is now hand-built, so the
   shape must match what the page already parses.

Use a disposable subscriber address for any erase test. The operation is irreversible.

**Verify:** `check-handler-coverage.sh` reports no gaps. The statistics page still renders every
panel.

---

## Phase 10 — Documentation

Update `docs/open-decisions.md` (Admin Auth currently records ORDS First Party Auth),
`docs/security-and-privacy.md`, `docs/hardening-checklist.md`, `docs/next-steps.md` line 37, and
`README.md` § Current State.

Re-sync three stale specification files from road-cal: `authentication-spec-v1.md`,
`database-session-context-v1.md`, `error-handling-contract-v1.md`. The last carries the `-20403` →
403 mapping phase 2 depends on.

Amend `authentication-spec-v1.md` §4.4 to record the `localStorage` deviation and its condition.

Write the backport note: what road-kit and road-cal would each have to do, including the principal
re-keying road-blogger avoided by never installing the scaffold.

---

## 11. Open risks

| Risk | Mitigation |
|---|---|
| The Auth0 permissions do not appear in the token | Phase 0b verifies this before any code is written. It is the single most likely silent failure. |
| `CREATE ANY CONTEXT` is refused on the free-tier database | Phase 0a establishes it first. Without it, phase 2 cannot deploy at all. |
| Converting ten report handlers changes response shapes | Phase 9 re-checks `StatsPage.tsx` against each. |
| The port drifts from road-cal | Consider porting `bin/check-road-kit-parity.sh` alongside. |

---

## 12. Version history

| Version | Date | Notes |
|---|---|---|
| 1.0 | 2026-08-20 | Initial plan. Nothing started. |
