# Specification Patch 01 — Auth0 in Place of the JWT Scaffold

**Version 2.0.** Rewritten 2026-08-20. Versions 1.0–1.7 accumulated a redesign of the authorisation
model that was never asked for, and it is now removed. The authorisation model is road-cal's,
unchanged, and is not in scope.

**Status:** design agreed, nothing implemented.

---

## 1. Purpose

Two pieces of working software exist, and neither is complete on its own:

- **Quorate** proves Auth0 can authenticate real people against ORDS on Autonomous Database. It has
  no roles, no permissions, and no identity model beyond a user row keyed on the Auth0 ID.
- **road-kit / road-cal** prove a full identity, role and permission model on ORDS. Their tokens
  come from a development-only scaffold that mints and signs its own, against three usernames
  hardcoded in a package body.

This patch joins them, in a real application. ROAD Blogger takes road-cal's authorisation model
whole, and takes its tokens from Auth0.

**What that proves.** `spec/authentication-spec-v1.md` §2 states as its first principle that ROAD
supports one application contract over multiple authentication backends, and that applications must
not fork their design based on which one is chosen. Nothing has ever demonstrated this — every ROAD
application to date runs the scaffold. When ROAD Blogger is working, road-kit will be shown to
support both the `ords_local_jwt_scaffold` profile and the `external_oidc` profile, with the same
tables, the same session package, the same endpoints and the same React screens behind both.

That, rather than road-blogger's admin page, is the deliverable.

**Explicitly out of scope.** The roles-and-permissions design, the `ROAD_*` tables, `ROAD_CTX_PKG`,
`ROAD_ADMIN_API`, and the React administration screens. These are taken from road-cal as they
stand. This patch changes **who issues the token** and nothing else about how authorisation works.

---

## 2. Terms

OAuth vocabulary is inconsistent, and one word in particular means three different things here.

**"Role":**

| Term | What it is | Where it lives |
|---|---|---|
| **Auth0 role** | A coarse label on a person — ADMIN or USER. Decides what goes in their token. | Auth0 |
| **ORDS role** | A built-in Oracle REST Data Services access label such as `SQL Developer`. **An Auth0 token can never carry one.** See §6.2. | The ORDS privilege definition |
| **Database role** | A row in `ROAD_ROLES`. The fine-grained model, managed at runtime by the ADMIN. | The application schema |

Others:

| Term | Plain meaning |
|---|---|
| **Audience** | The name of the API being called. Only a name — nothing fetches it, and it need not resolve. |
| **Issuer** | The name of whoever signed the token. Also only a name, compared as text. |
| **Key address** (`jwk_url`) | Where ORDS downloads Auth0's public key to check signatures. Unlike the two above, this **must** work over the network. |
| **Scope** | A permission name carried as text inside the token. ORDS matches it against the name of the rule protecting the address being called. |
| **Subject** | The person's Auth0 ID, such as `auth0\|69d4ef3a…`. Opaque; not an email address. |
| **Principal** | A row in `ROAD_PRINCIPALS` — the application's own record of a person who has signed in. |

---

## 3. Exactly what changes

### 3.1 Removed — the scaffold, and only the scaffold

| Artefact | What it did |
|---|---|
| `db/package_specs/jwt_scaffold_auth_api.pks`, `.pkb` | Checked passwords, minted and signed tokens |
| `db/tables/jwt_scaffold_config.*` | Held issuer, audience, scope list, lifetime and the private signing key |
| `api/modules/auth/` | Served `/jwt-auth/login` and the JWKS document |
| `bin/ensure-auth-key.sh` | Generated a per-environment RSA signing key |
| `bin/rotate-scaffold-credential.sh` | Changed the hardcoded passwords |
| `src/api/auth.ts` | Posted username and password to the login endpoint |
| `LoginPage.tsx` (the form) | The username and password form |

Auth0 replaces every one of these. ROAD Blogger never installs them in the first place — see §5.

### 3.2 Changed — same purpose, different values

| Artefact | Change |
|---|---|
| ORDS JWT profile registration | Identical `ORDS_SECURITY.CREATE_JWT_PROFILE` call. Three different values: issuer, audience and key address now point at Auth0. |
| `deploy/create/80_standalone.sql.tmpl` | Stops seeding a config table. Registers the profile only. |
| `bin/render-auth-config.sh` | Renders Auth0's values. **Gets simpler:** Auth0's key address does not depend on which database the app runs on, so the environment-derivation problem road-cal's spec patch 04 exists to solve largely disappears. |
| `src/utils/auth.ts`, `src/api/client.ts` | Where the token comes from changes. What they do with it does not. |
| `bin/get-test-token.sh` and the two auth test scripts | Need a different token source — see §8. |
| `LoginPage.tsx` (behaviour) | A "Sign in" button that redirects to Auth0, instead of a form. |

### 3.3 Untouched

`ROAD_CTX_PKG`. `ROAD_PRINCIPALS`, `ROAD_ROLES`, `ROAD_PERMISSIONS`, `ROAD_ROLE_PERMISSIONS`,
`ROAD_PRINCIPAL_ROLES`, `ROAD_CONFIG`. All ten operations in `ROAD_ADMIN_API` and the eight
addresses exposing them. `ERROR_API`. `SESSION_API`. `65_contexts.sql`. `/session/me/`. Every
`begin_request` and `require_permission` call in every handler. The ORDS privilege model. The React
administration screens — roles panel, principals panel, the three dialogs, `SessionContext`,
`useSession`, `RequirePermission` — about 1,900 lines in total.

**Why this holds.** `road_ctx_pkg.begin_request` takes the person's ID and reads the issuer *from
the ORDS JWT profile* rather than being told it. Repoint the profile at Auth0 and the identity
lookup follows automatically. It does not know, and does not need to know, who minted the token.
That was a deliberate decision when road-cal was built, and this patch is the test of it.

### 3.4 The one data change

`ROAD_PRINCIPALS` is keyed on issuer plus subject. Under the scaffold those are
`urn:road:<app>:<env>` and `ADMIN` / `USER1` / `USER2`. Under Auth0 they become the Auth0 address
and `auth0|…`.

An existing deployment would have to re-key its principal rows and carry their grants across.
**ROAD Blogger does not**, because it has no principal rows yet. That is the main reason
road-blogger is the right application to prove the change in.

---

## 4. Where each piece comes from

| Source | Take | Do not expect |
|---|---|---|
| **Quorate** `~/Projects/Quorate` | The Auth0 half: SPA configuration, `ORDS_SECURITY.CREATE_JWT_PROFILE` against Auth0, reading the verified ID from `:current_user`. Read `db/11_jwt_and_privilege.sql`, **not** `06` or `08` — those used package names wrong for ORDS 26.1 and were superseded. | A ROAD-shaped repository, or any role model. It has neither. |
| **road-kit / road-cal** | The authorisation half, entire and unmodified. | Their token issuer. That is what is being replaced. |
| **auth0-ords-adb-companion** (public) | Auth0 tenant setup rules and the troubleshooting list. | Anything about end users — it covers script logins only. |
| **`ords-authentication` skill** | Authoritative ORDS privilege and JWT-profile reference. | Auth0 specifics. |

**One thing not to copy from Quorate — its audience.** Quorate's is
`https://geb0d0f36a9a4b0-quoratedb.adb.uk-cardiff-1.oraclecloudapps.com/ords/quorate/`, the ORDS
address itself. The companion repository's own setup guide lists that under "Not recommended": the
audience is a logical name, compared as text and never fetched. Pinning it to a hostname is the same
class of mistake as road-cal's spec patch 04 — an auth setting that silently records which database
the app was first built against. Use a name: `https://api.roadblogger.simongriffiths.io`.

---

## 5. ROAD Blogger's two jobs

These are separate, and conflating them is what made earlier estimates unstable.

**Job 1 — give ROAD Blogger the stack it does not have.** It has none of §3.3: no `ROAD_*` tables,
no `ROAD_CTX_PKG`, no `ERROR_API`, no `/session/me/`, no administration screens. Its React app is a
single statistics page with no sign-in, no router guards and no token. This is the bulk of the work,
and it is a port of working code — nothing to design.

**Job 2 — wire Auth0 in where the scaffold would have gone.** §3.1 and §3.2.

Done together, ROAD Blogger never installs the scaffold and never performs the §3.4 migration.

---

## 6. Auth0 and ORDS

### 6.1 Auth0 objects

Reusing the existing tenant `dev-w22pb5hyqzah8s5o.uk.auth0.com`. ROAD Blogger gets its own API and
its own application within it, sharing nothing with Quorate but the tenant. Consequences accepted: a
`dev-` name appears in the issuer, and free-tier limits are shared.

| Object | Value |
|---|---|
| API name | `ROAD Blogger Admin API`, signed RS256 |
| API identifier (audience) | `https://api.roadblogger.simongriffiths.io` |
| Permissions on the API | `session.me.read`, `blog.api`, `road.admin.rw` — see §7 |
| Auth0 roles | `ADMIN`, `USER` |
| Application | One, type Single Page Application. Callback `…/ords/roadblogdev/ui/blog_admin/callback`. |
| Users | Two, on two of Simon's email addresses. One `ADMIN`, one `USER`. |

Derived, not chosen: issuer `https://dev-w22pb5hyqzah8s5o.uk.auth0.com/` — **the trailing slash
matters** — and key address `https://dev-w22pb5hyqzah8s5o.uk.auth0.com/.well-known/jwks.json`.

**RBAC must be enabled on the API, with "Add Permissions in the Access Token" switched on.** Without
it, Auth0 issues whatever the application asked for, both sign-ins receive identical tokens, and
§7's ADMIN/USER split silently enforces nothing.

The admin page has **no client secret** and must not use one. A browser cannot keep a password
hidden, which is why it signs people in by redirect. The Client Secret box on the Settings tab
serves other application types.

### 6.2 The ORDS privilege that must change

ROAD Blogger's current privilege carries an ORDS role:

```sql
l_roles(1)    := 'SQL Developer';   -- must be removed
l_patterns(1) := '/admin/*';
```

A privilege carrying an ORDS role requires the caller to hold that role *in addition to* the scope.
That works today only because ORDS first-party authentication puts a database account behind every
request. An Auth0 token carries no ORDS roles, so the requirement could never be met — every correct
token would be refused, with a message pointing nowhere near the cause.

Leave `p_roles` empty. Quorate does the same for `qt.api`.

---

## 7. The one addition on top of the swap

road-cal's scaffold issues **the same scope list to every user** — `session.me.read road.admin.rw` —
because a single configuration row cannot vary per person. Its own deploy template says so plainly:
reaching `/admin/*` at the ORDS layer means nothing, and `require_permission` against database-held
roles is the control.

Auth0 can vary the list per person, so the coarse ADMIN/USER split moves into the token:

| Auth0 role | Scopes issued | Reaches |
|---|---|---|
| `USER` | `session.me.read`, `blog.api` | `/session/me/` and ROAD Blogger's own admin endpoints |
| `ADMIN` | `session.me.read`, `blog.api`, `road.admin.rw` | the above, plus the role-administration endpoints |

**Nothing below this line changes.** Everyone who gets past ORDS is still subject to
`require_permission` against database-held roles, exactly as in road-cal. The fine-grained model —
which person holds which privilege — remains entirely in the database, managed by the ADMIN through
the React screens at runtime.

This is a strict improvement on road-cal: it removes the situation where every signed-in caller can
reach the administration endpoints and is turned away only by the database. It is also optional. If
it causes trouble, issuing all three scopes to everyone restores road-cal's exact behaviour with no
other change.

### 7.1 Provisioning

`ROAD_CONFIG.auto_provision_principals` should be **`Y`**. Every Auth0 user who is not the ADMIN
signs in as a `USER` and must appear in the administration screens holding nothing, so the ADMIN can
grant them privileges. With `N`, an unknown person is refused at sign-in, never becomes a principal,
and therefore never appears in the screens for the ADMIN to act on.

`default_principal_role` should name a role carrying **no permissions**. A new person can then sign
in and see nothing until granted something deliberately.

The ADMIN principal is seeded at deploy time: create the Auth0 user first, copy their ID from the
Auth0 Users page, and set `road_config.bootstrap_admin_subject` before deploying. Note that
road-kit's seed block grants the reserved `road.system_admin` role, so an application-level seed
block is additionally needed for ROAD Blogger's own roles.

---

## 8. ROAD Blogger-specific work

Three items are not straight ports.

**The ten report handlers.** They are `SOURCE_TYPE_COLLECTION_FEED` — plain SQL with no code around
them, so there is nowhere to call `begin_request` or `require_permission`. road-cal hit this and
converted `/session/me/` to PL/SQL for the same reason. Since the stated goal is a **complete**
model, these should be converted; leaving them as feeds would put ROAD Blogger's largest endpoint
group outside the very model this patch exists to prove. This is the largest non-port item: ten
handlers rewritten, and `StatsPage.tsx` re-checked against each response.

**Test tokens.** A browser sign-in cannot run in an automated test. Add one Auth0
machine-to-machine application so tests can obtain a token without a browser, and seed a principal
for it in `dev` and `test` only — its ID is `<client_id>@clients`, which resolves to no principal
otherwise, producing a puzzling refusal from inside the handler on an otherwise valid token. Never
seed it in production.

For the negative cases the §12 conformance table requires, a second throwaway Auth0 API supplies
genuinely wrong-audience tokens. Wrong-*issuer* is not testable within one tenant: every token
carries the same issuer, and a token signed by anything else fails on signature first, so the test
would pass while covering something other than the claim it names. Record that as a known gap rather
than faking it.

**Three stale specification files.** `authentication-spec-v1.md`, `database-session-context-v1.md`
and `error-handling-contract-v1.md` in this repository are older than road-cal's copies. The last
carries the `-20403` → HTTP 403 mapping that `road_ctx_pkg` depends on. Re-sync all three.

---

## 9. What road-kit gains

On completion, road-kit can state — and demonstrate — that its authentication contract supports two
provider profiles with no change to application code. The evidence is that §3.3 is untouched.

The back-port to road-kit and road-cal is then §3.1 and §3.2, plus the §3.4 re-keying they need and
ROAD Blogger avoids. Whether they *should* move, or keep the scaffold as the documented development
option, becomes a real choice rather than an aspiration — which is what
`road-cal/planning/auth-hardening-questions.md` §6 question 4 asks and could not previously answer.

---

## 10. Sizing

| Job | Content | Days |
|---|---|---|
| Auth0 setup | §6.1 | 0.5 |
| ORDS trust and privileges | §3.2, §6.2 | 1 |
| Port the database stack | Tables, `ROAD_CTX_PKG`, `ERROR_API`, `SESSION_API`, contexts, seed, bootstrap | 2–3 |
| Port `ROAD_ADMIN_API` and its endpoints | Ten operations, eight addresses | 2 |
| React: sign-in and token handling | Auth0 library, redirect, guards, client changes | 1.5 |
| React: administration screens | ~1,900 lines ported | 3 |
| Convert the ten report handlers | §8 | 2 |
| Tests | §8, plus the conformance suite | 1.5 |
| Documentation | §11 | 0.5 |

**Roughly 14–16 days.** Most of it is porting proven code rather than designing, so the risk is
lower than the number suggests. The Auth0 swap itself — the part this patch is named for — is about
a day and a half of that.

---

## 11. Documents to update on completion

| Document | Change |
|---|---|
| `docs/open-decisions.md` § Admin Auth | Currently records ORDS First Party Auth as the decision. Replace. |
| `docs/security-and-privacy.md` | Closes the open admin-auth question. |
| `docs/hardening-checklist.md` | The two admin-auth items become testable against §8's suite. |
| `docs/next-steps.md` | Line 37 asks the question this patch answers. |
| `spec/authentication-spec-v1.md` | Re-sync, then record that `external_oidc` is implemented and where. |
| `spec/database-session-context-v1.md`, `spec/error-handling-contract-v1.md` | Re-sync from road-cal. |

---

## 12. Open questions

1. **Where does the token live in the browser?** Agreed: `localStorage` with rotating refresh
   tokens, so sessions survive a page refresh. This deviates from `authentication-spec-v1.md` §4.4,
   which forbids `localStorage`, and must be recorded there as an amendment with its condition —
   that nothing untrusted runs on the admin page's address.
2. **Is the wrong-issuer test gap acceptable?** §8.
3. **Do development and production share one Auth0 API definition?** Separate identifiers per
   environment make the wrong-audience test cheap, at the cost of more Auth0 objects.

---

## 13. Version history

| Version | Date | Notes |
|---|---|---|
| 1.0–1.7 | 2026-08-20 | Superseded. Progressively re-designed the authorisation model, which was never in scope. Retained outside the repository only. |
| 2.0 | 2026-08-20 | Rewritten around the actual change: replace the token issuer, keep road-cal's authorisation model whole. States the real deliverable — proving road-kit supports both a development scaffold and an external identity provider behind one application contract. |
