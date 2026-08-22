# How authentication works in ROAD Blogger

**Written 2026-08-21.** A plain-language description of what is set up, and why.

This assumes you know Oracle REST Data Services (ORDS) well and know nothing at all about OAuth 2,
Auth0 or JSON Web Tokens. Every term is defined before it is used. It is longer than it needs to be
for someone who already knows the vocabulary, and that is deliberate.

---

## 1. The whole thing in one paragraph

A person opens the ROAD Blogger admin page in their browser. The page has no login form. It sends
them to Auth0 — an outside company whose only job is to check who people are — and Auth0 sends them
back carrying a **token**: a small piece of signed text saying "this is person X, and they are
allowed to do A, B and C". The browser then puts that token on the front of every request it makes
to ORDS. ORDS checks the token is genuine and checks it carries the right permission name for the
address being requested. If it does, the request reaches the PL/SQL handler, which looks the person
up in our own `ROAD_PRINCIPALS` table and checks, in the database, whether that particular person is
allowed to perform that particular operation. Three separate checks, in three separate places,
answering three different questions.

---

## 2. What was there before, and why we changed it

The admin endpoints used to be protected by **ORDS first-party authentication**. In that model,
ORDS itself holds the accounts, and the ORDS privilege protecting `/admin/*` required the built-in
ORDS role called `SQL Developer`. Requiring an ORDS role means requiring a database account behind
every request. That works, but it means every administrator needs a database account, and there is
nowhere to record anything about a person beyond that.

The change is that **Auth0 now decides who the caller is**, instead of ORDS. Nothing else about how
authorisation works changed — the roles-and-permissions model in the database is
road-cal's, taken whole and unmodified.

**The real reason for the exercise is not ROAD Blogger's admin page.** `spec/authentication-spec-v1.md`
§2 has claimed since it was written that a ROAD application can swap its identity provider without
changing its own design. Nothing had ever demonstrated that. Quorate proved Auth0 works against
ORDS but has no roles or permissions; road-kit and road-cal prove the roles-and-permissions model
but get their tokens from a development-only scaffold that mints and signs its own against three
hardcoded usernames. ROAD Blogger joins the two halves. The evidence that it worked is that 80
tests ported from those two repositories pass **without a single edit**.

---

## 3. Vocabulary

OAuth's vocabulary is genuinely bad. Several words mean something other than what they sound like,
and one word means three unrelated things. This section is the reference for the rest of the
document.

### 3.1 The words that mislead

| Word | What it sounds like | What it actually means here |
|---|---|---|
| **Audience** | A group of people | The *name of the API being called*. Just a name. Nothing ever fetches it. Ours is `https://api.roadblogger.simongriffiths.io`, which is not a real web address and does not need to be. |
| **Issuer** | Something that issues things | The *name of whoever signed the token*. Also just a name, compared as text. Ours is `https://dev-w22pb5hyqzah8s5o.uk.auth0.com/` — **the trailing slash is part of it**. |
| **Scope** | A range or extent | A *permission name carried as text inside the token*. Ours are `session.me.read`, `blog.api` and `road.admin.rw`. |
| **Subject** | The topic of something | The *person's identifier at Auth0*, e.g. `auth0\|6a8843653869644410786a7f`. Opaque — not an email address, not a name. |
| **Bearer** | — | Literally "whoever is carrying this". A bearer token works like a train ticket: possession is the whole proof. There is no second factor, no signature from the caller. This is why tokens are short-lived and why they must never appear in a URL. |
| **Machine-to-machine application** | Some kind of integration | A *login for a script*. It has a client ID and a password, and no person behind it. We have two, purely for automated tests. |

### 3.2 "Role" means three different things

This is the worst one, and it is the source of the single biggest bug in this work.

| Term | What it is | Where it lives | Example |
|---|---|---|---|
| **Auth0 role** | A coarse label on a person that decides what permissions go into their token | Auth0 | `ADMIN`, `USER` |
| **ORDS role** | A built-in ORDS access label, which only ORDS first-party authentication can supply, because it maps to a database account. **An Auth0 token can never carry one.** | The ORDS privilege definition | `SQL Developer` |
| **Database role** | A row in our own `ROAD_ROLES` table, granted to a person at runtime through the admin screens | The application schema | `blog.admin`, `blog.viewer` |

Whenever this document says "role" it says which kind.

### 3.3 What a token actually is

A **JSON Web Token** (JWT, pronounced "jot") is one long string of text with three parts separated
by full stops:

```
eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6Ii4uLiJ9 . eyJpc3MiOiJodHRwczovL2Rldi13Mj... . NHVhZ2Vz...
└──────────── header ────────────┘   └──────────── payload ────────────┘   └── signature ──┘
```

- The **header** says which algorithm signed it and which key was used.
- The **payload** is a small JSON document. Each field in it is called a **claim**. The claims we
  care about are `iss` (issuer), `aud` (audience), `sub` (subject), `exp` (expiry time), `iat`
  (issued-at time) and `scope` (the space-separated list of permission names).
- The **signature** proves the first two parts have not been altered.

Two things people usually get wrong about this:

1. **It is not encrypted.** The header and payload are Base64-encoded, which is an encoding, not a
   cipher. Anyone holding a token can read every claim in it. Paste one into jwt.io and you will
   see the lot. Nothing secret goes in a token.
2. **The signature does not require a shared password.** Auth0 signs with a **private key** that
   only Auth0 holds. Anyone can verify that signature using the matching **public key**, which
   Auth0 publishes openly. That is what "RS256" means — an asymmetric algorithm, one private key
   for signing and one public key for checking. The alternative, HS256, uses one shared password
   for both, which would mean giving our database a copy of Auth0's signing secret. We do not use
   it and could not: ORDS verifies by downloading a public key, and HS256 has no public key to
   download.

The published public keys live at a fixed address called the **JWKS URL** — JSON Web Key Set. Ours
is `https://dev-w22pb5hyqzah8s5o.uk.auth0.com/.well-known/jwks.json`. Unlike the issuer and the
audience, this one is a real address that must work over the network, because the database actually
fetches it.

### 3.4 Why the browser redirects instead of posting a password

The admin page is a **single-page application** — a bundle of JavaScript, HTML and CSS served to
the browser, which then runs entirely on the visitor's machine. Everything in that bundle is
readable by anyone who opens developer tools. So the page **cannot hold a password**, and therefore
cannot authenticate anyone itself.

The way round this is the **redirect flow**: the page navigates the browser away to Auth0's own
website, the person types their password into Auth0's page (never ours), and Auth0 sends the
browser back to an address we registered in advance, carrying a one-time code that the page
exchanges for a token. Our application never sees the password and holds no secret of any kind.

This is why the Auth0 console shows a **Client Secret** box for our admin application that we
deliberately leave alone. That box exists because the same settings screen serves other application
types. Using it here would be putting a password into a public bundle.

---

## 4. The three layers

Each layer answers one question, and none of them can answer another layer's question.

| Layer | Question it answers | Where the answer is configured |
|---|---|---|
| **Auth0** | Who is this person, and are they an administrator of this application? | Two Auth0 roles: `ADMIN` and `USER` |
| **ORDS** | May a token carrying these permission names reach this URL? | Three scope-based ORDS privileges |
| **Database** | May this specific person perform this specific operation? | `ROAD_*` tables, checked by `road_ctx_pkg.require_permission` |

**Auth0 is deliberately coarse.** It knows two things about a person: that they exist, and whether
they are an administrator. It knows nothing about blog posts, subscribers or reports. Everything
finer-grained lives in the database and is granted and revoked at runtime by an administrator using
the React screens, with no Auth0 involvement and no deployment.

That split is the design requirement, not an accident of porting. The Auth0 side is the part you
would have to reconfigure in a console if it changed; keeping it to two values means it almost never
has to change.

---

## 5. What actually happens, step by step

### 5.1 Signing in

```mermaid
sequenceDiagram
    participant B as Browser (admin page)
    participant A as Auth0
    participant O as ORDS
    participant D as Database (PL/SQL)

    B->>B: No token stored — show "Sign in" button
    B->>A: Redirect to Auth0 (client id, audience, scopes wanted)
    A->>A: Person types email + password on Auth0's own page
    A->>B: Redirect back to /ui/blog_admin/callback with a one-time code
    B->>A: Exchange the code for tokens
    A->>B: Access token (signed JWT) + refresh token
    B->>B: Store in localStorage
```

The token Auth0 issues contains, among other claims:

```json
{
  "iss": "https://dev-w22pb5hyqzah8s5o.uk.auth0.com/",
  "aud": "https://api.roadblogger.simongriffiths.io",
  "sub": "auth0|6a8843653869644410786a7f",
  "scope": "openid profile email session.me.read blog.api road.admin.rw",
  "exp": 1755800000,
  "iat": 1755713600
}
```

For someone with the Auth0 `USER` role, that same request produces a token whose `scope` omits
`road.admin.rw`. **The browser asks for all three every time; Auth0 hands back only the ones the
person's Auth0 role actually holds.** Asking for more than you hold is normal and is exactly how the
filtering is meant to work — it is not an error.

### 5.2 Making a request

```mermaid
sequenceDiagram
    participant B as Browser (admin page)
    participant O as ORDS
    participant A as Auth0 JWKS
    participant D as Database (PL/SQL)

    B->>O: GET /ords/roadblogdev/session/me/<br/>Authorization: Bearer eyJhbGci...
    O->>A: Fetch public keys (cached)
    O->>O: Check signature, iss, aud, exp, iat
    O->>O: Does the token's scope contain the privilege name<br/>protecting this URL pattern?
    alt any check fails
        O-->>B: 401 Unauthorized
    else all pass
        O->>D: Run the handler, with :current_user = the sub claim
        D->>D: road_ctx_pkg.begin_request(:current_user)<br/>→ find the row in ROAD_PRINCIPALS
        D->>D: require_permission('blog.reports.read')
        alt no such principal, or not ACTIVE
            D-->>B: 401
        else principal lacks the permission
            D-->>B: 403
        else
            D-->>B: 200 + data
        end
    end
```

**The one thing ORDS passes down to PL/SQL is `:current_user`, which holds the token's `sub` claim.**
Nothing else from the token is visible to the database. That is why `session_api.get_scope` returns
null and says so at length in a comment: the database genuinely cannot know what scopes the caller
presented, and returning a stored value there would report a scope the caller might not hold.

The issuer is not passed down either. `road_ctx_pkg.begin_request` reads it from the schema's own
registered ORDS JWT profile by selecting from `USER_ORDS_JWT_PROFILE`. That is safe because ORDS
already refused any token whose `iss` did not match that profile — so the profile's issuer is, by
construction, the issuer the caller presented. **This is the hinge the whole exercise turns on.**
Because the database reads the issuer from the profile rather than being told it, repointing the
profile at Auth0 made the identity lookup follow automatically, with no change to any handler.

---

## 6. What is configured, and where

### 6.1 In Auth0

Tenant `dev-w22pb5hyqzah8s5o.uk.auth0.com`. Shared with Quorate; ROAD Blogger has its own API,
applications, roles and users inside it and shares nothing else. A "tenant" is just your own walled
area of Auth0 — a tenant boundary is why `dev-` appears in our issuer name and why that is cosmetic
rather than meaningful.

Full instructions, which are also the record of what exists, are in
[planning/auth0-manual-setup.md](../planning/auth0-manual-setup.md).

**One API.** In Auth0, an "API" is a registration describing something that will receive tokens. It
does not connect to anything.

| Field | Value |
|---|---|
| Name | `ROAD Blogger Admin API` |
| Identifier (this becomes the audience) | `https://api.roadblogger.simongriffiths.io` |
| Signing algorithm | RS256 |
| Permissions defined on it | `session.me.read`, `blog.api`, `road.admin.rw` |

Two switches on that API matter more than anything else in the console: **Enable RBAC** and **Add
Permissions in the Access Token**. RBAC stands for role-based access control. With those off, Auth0
hands out whatever the application asked for, both users get identical tokens, and the entire
ADMIN/USER distinction silently does nothing while appearing to work.

**Two Auth0 roles.**

| Auth0 role | Permissions it holds |
|---|---|
| `USER` | `session.me.read`, `blog.api` |
| `ADMIN` | `session.me.read`, `blog.api`, `road.admin.rw` |

ADMIN holds everything USER holds, plus the administration permission — an administrator also uses
the application normally.

**Three applications.** An Auth0 "application" is a client that may request tokens.

| Application | Type | Has a secret? | Purpose |
|---|---|---|---|
| `ROAD Blogger Admin` | Single Page Application | **No, and must never have one** | The admin page people sign into |
| `ROAD Blogger Test` | Machine-to-machine | Yes | Automated tests; holds all three permissions |
| `ROAD Blogger Test Viewer` | Machine-to-machine | Yes | Automated tests; holds only the two lesser permissions |

Creating the API and creating an application does **not** connect them. Each application has to be
authorised against the API separately, under **API Access**, and there are two tabs which are not
interchangeable: **User-Delegated Access** (a person signs in through a browser) for the admin page,
and **Client Access** (a script signs in as itself) for the two test logins.

**Two users**, on two of your email addresses, one with each Auth0 role. Deliberately two accounts
rather than one account holding both roles: if one account held both, every token would carry every
permission and routine work would run with administrator authority, which is the exact thing having
two roles exists to prevent.

**Refresh token rotation is on**, with an absolute expiry. A **refresh token** is a longer-lived
credential used to obtain a new access token when the current one expires, without sending the
person back to sign in. **Rotation** means each refresh token can be used once and is then replaced;
reuse of an old one is detected and treated as theft.

### 6.2 In ORDS

**One schema-level JWT profile**, registered by
[`deploy/create/80_standalone.sql.tmpl`](../deploy/create/80_standalone.sql.tmpl) and rendered into
the generated file by [`bin/render-auth-config.sh`](../bin/render-auth-config.sh):

```sql
ords_security.create_jwt_profile(
  p_issuer          => 'https://dev-w22pb5hyqzah8s5o.uk.auth0.com/',
  p_audience        => 'https://api.roadblogger.simongriffiths.io',
  p_jwk_url         => 'https://dev-w22pb5hyqzah8s5o.uk.auth0.com/.well-known/jwks.json',
  p_allowed_skew    => 30,       -- seconds of clock difference tolerated
  p_allowed_age     => 86400,    -- max token age measured from its iat claim
  p_role_claim_name => null      -- null means: match against the scope claim
);
```

This is the whole of "ORDS trusts Auth0". Four things to note:

- `p_role_claim_name => null` is what selects **scope-based** authorisation. Set it to a claim name
  and ORDS would instead look for role names in that claim, which would be a different design.
- `p_allowed_age` must be at least the token lifetime configured on the Auth0 API, or perfectly
  valid unexpired tokens start being refused once they get old enough. Shorten both together or
  neither.
- `create_jwt_profile` **snapshots** these values rather than reading them live, so changing any of
  them means deleting and recreating the profile. The deploy script does exactly that, which is why
  it is re-runnable.
- The values are rendered from environment variables rather than committed as literals, because
  they differ per environment, and a per-environment value baked into a deploy script is how
  road-cal's outage happened.

**Three privileges**, each protecting a URL pattern:

| ORDS privilege | Protects | Which Auth0 roles carry it |
|---|---|---|
| `blog.api` | `/admin/*` | both |
| `session.me.read` | `/session/*` | both |
| `road.admin.rw` | `/access/*` | ADMIN only |

**The privilege name, the Auth0 permission name, and the text in the token's `scope` claim are all
the same string, three times over.** ORDS does nothing cleverer than matching text. If you rename
one you must rename all three, and a typo produces a plain 401 with no diagnostic.

Anything with no matching pattern is public. That is how the subscribe, unsubscribe, analytics and
search endpoints stay open — not by being marked public, but by no privilege pattern covering them.

**`p_roles` is left empty in all three, and that is the substance of the change.**

```sql
l_roles owa.vc_arr;   -- deliberately never populated
```

An ORDS role named here would be a *second* requirement layered on top of the scope check: the
caller would have to hold the named ORDS role **as well as** presenting the permission name. Under a
scope-based JWT profile, ORDS reads no claim for ORDS role names at all, so a token conveys none and
that requirement can never be satisfied. Naming any role there refuses every correct token, with a
401 that says nothing about roles and looks exactly like a mistyped audience. The old
`admin.privilege` named `SQL Developer`; removing it was the single most important line of the
migration.

### 6.3 In the database

Six tables, ported unchanged from road-cal:

| Table | Holds |
|---|---|
| `ROAD_PRINCIPALS` | One row per person who has signed in. Keyed by `(issuer, subject)`, unique. Has a `status` of ACTIVE, SUSPENDED or RETIRED. |
| `ROAD_ROLES` | The database roles, e.g. `blog.admin`. Some flagged reserved. |
| `ROAD_PERMISSIONS` | The individual permissions, e.g. `blog.reports.read`. |
| `ROAD_ROLE_PERMISSIONS` | Which permissions each role composes. |
| `ROAD_PRINCIPAL_ROLES` | Which roles each person holds. |
| `ROAD_CONFIG` | Key/value settings, including `auto_provision_principals` and `default_principal_role`. |

A **principal** is our own record of a person. It is separate from their Auth0 account on purpose:
Auth0 knows they exist, we decide what they may do.

`ROAD_CTX_PKG` is the package handlers call. Two calls, at the top of each protected handler:

```plsql
if not road_ctx_pkg.begin_request(:current_user) then
  owa_util.status_line(401); ... return;
end if;
road_ctx_pkg.require_permission('blog.reports.read');
```

`begin_request` clears any leftover context first (ORDS pools connections, so the session may still
be carrying the previous caller), resolves `(issuer, subject)` to a principal, refuses anything not
ACTIVE, and loads that principal's roles and effective permissions into an Oracle **application
context** in a single query. `require_permission` then reads that context rather than the tables, so
a handler making ten checks still costs one query.

The application context is named `ROAD_CTX_<schema>` — derived from the schema name, not fixed,
because application contexts are database-global and every ROAD application shares one Autonomous
Database. It is created `using road_ctx_pkg`, which is a real security control: no other code in the
schema can write identity into it, so a handler cannot promote itself by calling
`dbms_session.set_context` directly.

**Automatic provisioning is on** (`auto_provision_principals = 'Y'`). Someone Auth0 authenticates
whom we have never seen gets a principal row created for them automatically, granted the
`default_principal_role` — which is the role named `user`, holding `session.read` and nothing else.
So a new person can sign in and see nothing until an administrator grants them something. With
provisioning off they would be refused at sign-in, never become a principal, and therefore never
appear in the admin screens for anyone to grant anything to.

Currently seeded:

- Database roles: `road.system_admin`, `road.user_admin` (both reserved, framework-level), `user`
  (the default), `blog.admin`. Plus `blog.viewer`, which was created at runtime through the admin
  screen — it is data, not seed, and a rebuild would not recreate it.
- Three principals: your admin account, your ordinary account, and one for the test script
  (`LZXYDH9WzP05DqiI0du5vPpJ23Su29pC@clients`).

The first administrator is a chicken-and-egg problem — you need an administrator to grant anyone
administrator rights. It is solved by seeding at deploy time: you create the Auth0 user first, copy
their subject out of the Auth0 users list, and set `road_config.bootstrap_admin_subject` before
deploying.

### 6.4 In the React admin page

| File | Job |
|---|---|
| [`src/config/auth0.ts`](../blog_admin/src/config/auth0.ts) | Domain, client ID, audience, requested scopes. Every value is public and belongs in git. |
| [`src/context/AuthContext.tsx`](../blog_admin/src/context/AuthContext.tsx) | **The isolation layer.** The only file that imports Auth0. |
| [`src/api/client.ts`](../blog_admin/src/api/client.ts) | Attaches `Authorization: Bearer …` to every request; handles 401 centrally. |
| [`src/main.tsx`](../blog_admin/src/main.tsx) | Wires it together; `TokenBridge` hands the token getter to the API client. |
| [`src/components/RequireAuth.tsx`](../blog_admin/src/components/RequireAuth.tsx) | Route guard: is anyone signed in? |
| [`src/components/RequirePermission.tsx`](../blog_admin/src/components/RequirePermission.tsx) | Route guard: does this principal hold this **database** permission? |

`AuthContext` matters more than it looks. **No feature component imports Auth0.** They see
`isAuthenticated`, a display name, `signIn`, `signOut` and `getToken` — an interface that says
nothing about who issued the token. That is what makes the provider swappable at all, and a
`StatsPage` that called `useAuth0()` directly would quietly undo the whole demonstration.

Three details in there that were each paid for with a bug:

- **The token getter is registered during render, not in a `useEffect`.** React runs child effects
  before parent effects, so with it in an effect the `SessionProvider` — a child — fired its
  `/session/me/` request before the getter existed. No header, 401, full-page redirect, remount,
  repeat: an infinite refresh loop.
- **The 401 redirect has a five-second cooldown**, recorded in `sessionStorage` rather than a module
  variable, because a full page load resets module state and it is precisely across reloads that the
  loop happens. Any future cause of an early 401 now produces one redirect and a visible error
  rather than a page that thrashes silently.
- **The route guards guard different things.** `RequireAuth` asks "is anyone signed in" and bounces
  to the sign-in page. `RequirePermission` asks "may this principal", and gates on the *database*
  permission `road.role.grant`, not on the Auth0 scope `road.admin.rw`. Gating the screens on the
  scope would show them to someone the server then refuses.

Neither guard is a security control. Every endpoint behind them is protected by ORDS and, where
phase 9 has reached, by `require_permission`. Deleting both components would make the application
rude, not insecure.

---

## 7. Decisions worth knowing about

**The audience is a name, not our ORDS address.** Quorate used its own ORDS URL as its audience,
which permanently ties its configuration to one database. Auth0's own guidance lists that under "not
recommended". Ours is `https://api.roadblogger.simongriffiths.io`, which resolves to nothing and
never needs to — it is compared as text and never fetched. Moving the application to another
database changes nothing about it.

**The trailing slash on the issuer.** Auth0 puts `https://dev-….uk.auth0.com/` in every token, with
the slash. ORDS compares that as text. Without the slash the two strings differ by one character and
every token is rejected with a generic 401.

**Tokens live in `localStorage`, which the spec forbids.** `spec/authentication-spec-v1.md` §4.4
says `sessionStorage` only. We deviate so that sessions survive a page refresh, and this is a
recorded deviation with a condition attached: nothing untrusted may execute on the admin page's
address. The admin page is a closed build with no third-party scripts and no user-authored HTML, and
that must stay true. Refresh token rotation is what makes it tolerable — without rotation this would
be a long-lived credential sitting at rest in a place any script on the page could read.

**Two ORDS checks and one database check is not redundant.** ORDS asks whether this token may reach
this address. The package asks whether this principal may perform this operation. The second also
holds for a caller that is not an ORDS handler at all. In road-kit the ORDS gate is decorative,
because the scaffold issues identical scopes to everyone; here it is real, because Auth0 varies the
scopes per person. That difference is the improvement this work delivers, and it is also why
road-kit's copy of the same file carries a comment saying the opposite.

---

## 8. How it is tested

`bin/get-test-token.sh` obtains a token from Auth0 using the **client credentials grant** — a script
signing in as itself with a client ID and secret, because a browser redirect cannot run unattended.
That secret is the only real password anywhere in this design. It lives in the environment and never
in git.

`test/endpoint/auth-conformance.endpoint.sh` makes `spec/authentication-spec-v1.md` §12's required
tests runnable. Previously that table existed as prose and had never been run.

| Case | How it is covered |
|---|---|
| No token | Covered |
| Valid token reaches a protected endpoint | Covered |
| Malformed token | Covered |
| Well-formed token, broken signature | Covered |
| Wrong audience | Needs a throwaway second Auth0 API — **not yet created**, so this row skips |
| Wrong issuer | **Deliberately not covered.** See below. |
| Valid token missing the required scope | Covered, by the narrow test application |

**Wrong-issuer is a deliberate gap, not an oversight.** Every token this tenant issues carries the
same issuer, and a token from any other source fails *signature* validation before its issuer is
ever examined — so the assertion would pass while covering something other than the claim it names.
Closing it properly needs a second Auth0 tenant. Do not "fix" it with a locally-signed token.

**There are two machine-to-machine test applications rather than one, and that was forced.** The
plan was one application requesting fewer scopes than it holds. Measured on 2026-08-21: Auth0
**ignores a narrowed scope request on a client-credentials grant** and returns everything the
application was granted. A token asked for with two permissions came back carrying three. The only
way to obtain a genuinely narrow token is a genuinely narrow application — which is also stronger,
because that credential is *incapable* of minting an administrative token however carelessly a test
is written.

That narrow token is what proves ORDS is matching scope at all, rather than admitting any correctly
signed token for the right audience. Confirmed by hand with a real USER sign-in too, but a fact
confirmed by hand once is not a fact a test suite protects.

`test/endpoint/role-separation.endpoint.sh` checks both layers: the narrow token is refused at
`/access/*` (ORDS), admitted at `/admin/status` (also ORDS, proving the refusal was about scope and
not about the endpoint being broken), and the full token succeeds.

---

## 9. What is not finished

Phases 0–9 of 11 are complete and deployed to `dev`. `bin/check-handler-coverage.sh` passes: all
14 previously-uncovered admin handlers now call `begin_request` and hold a specific
`require_permission`, and the accepted gap below is closed — any signed-in person could reach
`/admin/gdpr/*` before phase 9, because `blog.api` covers all of `/admin/*` and no handler checked
a finer-grained permission. It now requires `blog.subscriber.read` or `blog.subscriber.erase`.

**Phase 10 — documentation, the last of the eleven phases (0–10).** In progress: the specs,
`docs/open-decisions.md`, `docs/security-and-privacy.md`, `docs/hardening-checklist.md`,
`docs/next-steps.md`, `README.md` and this file are being brought current with phase 9, and a
backport note (`planning/backport-note-01-auth0-for-road-kit-road-cal.md`) records what road-kit
and road-cal would each need to do to make the same move.

**Your ordinary account currently holds `blog.admin`**, granted while testing the admin screens. That
collapses the two-account separation until it is revoked.

**The throwaway wrong-audience Auth0 API has not been created**, which is why that conformance row
skips rather than passes.

**Phase 10 is documentation.** `docs/open-decisions.md` still records ORDS first-party
authentication as the decision. Three specification files in this repository are older than
road-cal's copies and need re-syncing.

**road-kit and road-cal are still on the scaffold.** Their migration is the same two steps ROAD
Blogger took, plus one ROAD Blogger avoided entirely: re-keying existing principal rows from
`urn:road:<app>:<env>` / `ADMIN` to the Auth0 issuer and `auth0|…` subjects. ROAD Blogger had no
principal rows when it started, which is the main reason it was the right application to prove this
in.
