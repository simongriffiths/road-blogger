# Auth0 Manual Setup — ROAD Blogger

**For:** `planning/build-plan-01-auth0-adoption.md` phase 0b.

These steps are done by hand in the Auth0 console. Nothing here can be scripted from the repository,
and nothing in the build plan can start until section 8 verifies.

**Tenant:** `dev-w22pb5hyqzah8s5o.uk.auth0.com` — the existing tenant, shared with Quorate. ROAD
Blogger gets its own API, its own application, its own roles and its own users inside it. It shares
nothing with Quorate except the tenant itself.

---

## Confirmed values

No placeholders. The ORDS host was verified on 2026-08-21 — road-blogger shares the Quorate
database, so it shares its ORDS host:

```
https://geb0d0f36a9a4b0-quoratedb.adb.uk-cardiff-1.oraclecloudapps.com
```

Checked at the same time: the admin page is live (200), `/admin/status` still refuses
unauthenticated callers (401), and an extensionless path such as `/callback` already returns
`index.html` — so the callback address below needs no change on the ORDS side.

---

## 1. Create the API

**Applications → APIs → Create API**

| Field | Value |
|---|---|
| Name | `ROAD Blogger Admin API` |
| Identifier | `https://api.roadblogger.simongriffiths.io` |
| Signing Algorithm | `RS256` |

**On the Identifier.** It is only a name. Nothing ever fetches it, it does not have to be a real web
address, and it should never be changed once anything is using it. Do **not** use your ORDS address
here — Quorate did, which permanently ties its configuration to one database. This value must later
match, character for character, what is registered in ORDS.

**On the signing algorithm.** It must be RS256. ORDS verifies signatures by downloading Auth0's
public key; HS256 has no public key to download.

---

## 2. Turn on role-based permissions

**Your new API → Settings → RBAC Settings**

Switch on **both**:

- ☑ **Enable RBAC**
- ☑ **Add Permissions in the Access Token**

**This is the most important switch in this document.** With it off, Auth0 gives out whatever
permissions the application asks for, your two users receive identical tokens, and the whole
ADMIN/USER distinction silently does nothing. It will look like it works.

---

## 3. Define the three permissions

**Your new API → Permissions**

| Permission | Description |
|---|---|
| `session.me.read` | Read own session identity |
| `blog.api` | Use the ROAD Blogger admin API |
| `road.admin.rw` | Administer roles and privileges |

Spelling matters exactly. Each of these names must be identical to the name of an ORDS rule created
in build plan phase 1. ORDS does nothing cleverer than matching the text.

---

## 4. Create the two roles

**User Management → Roles → Create Role**, twice.

| Role name | Description | Permissions to add |
|---|---|---|
| `USER` | Ordinary ROAD Blogger user | `session.me.read`, `blog.api` |
| `ADMIN` | ROAD Blogger administrator | `session.me.read`, `blog.api`, `road.admin.rw` |

For each role, open it, go to the **Permissions** tab, click **Add Permissions**, choose
`ROAD Blogger Admin API`, and tick the ones listed above.

**ADMIN gets all three, including the two USER has.** An administrator also uses the application
normally, so they need everything an ordinary user needs plus the administration permission.

**These roles are deliberately coarse.** They answer one question — is this person an administrator
of the application? Everything finer than that lives in the database and is managed from inside the
app, which is the whole point of the design.

---

## 5. Create the application

**Applications → Applications → Create Application**

| Field | Value |
|---|---|
| Name | `ROAD Blogger Admin` |
| Type | **Single Page Web Applications** |

Then open **Settings** and set:

| Field | Value |
|---|---|
| Allowed Callback URLs | `https://geb0d0f36a9a4b0-quoratedb.adb.uk-cardiff-1.oraclecloudapps.com/ords/roadblogdev/ui/blog_admin/callback` |
| Allowed Logout URLs | `https://geb0d0f36a9a4b0-quoratedb.adb.uk-cardiff-1.oraclecloudapps.com/ords/roadblogdev/ui/blog_admin/` |
| Allowed Web Origins | `https://geb0d0f36a9a4b0-quoratedb.adb.uk-cardiff-1.oraclecloudapps.com` |

Save.

**Do not use the Client Secret on this screen.** A browser cannot keep a password hidden, which is
why this application type signs people in by redirecting them to Auth0 instead. The Client Secret
box appears because the same screen serves other application types. If you copy it anywhere, change
it afterwards.

**Do not add these addresses to the existing `Quorate` application instead.** Callback addresses
belong to the application, not the API. Merging them would let a sign-in started by one product
finish on the other's web address.

### 5a. Authorise the application to use the API

**Creating the API and creating the application does not connect them.** This tenant uses Auth0's
per-application API access model, so an application must be explicitly authorised against an API
before it may request tokens for it. Miss this and sign-in fails before the login screen with:

```
invalid_request
Client "<client id>" is not authorized to access resource server
"https://api.roadblogger.simongriffiths.io".
```

**ROAD Blogger Admin → API Access → ROAD Blogger Admin API → User-Delegated Access → Configure**

Grant the three permissions: `session.me.read`, `blog.api`, `road.admin.rw`.

**User-Delegated Access, not Client Access.** They are the two ways of getting a token, and they are
not interchangeable:

| Tab | Means | Used by |
|---|---|---|
| **User-Delegated Access** | A person signs in through the browser and the token is issued on their behalf | This application |
| **Client Access** | A script signs in as itself with a password | The test login in §9 |

Granting all three permissions here does **not** mean every user receives all three. This setting
decides what the application may *ask for*; §2's RBAC switch then filters that down to what the
signed-in person's role actually holds. Both have to be right — the application must be allowed to
ask, and the person must be entitled to receive.

### 5b. Refresh token rotation

**Same application → Settings → Advanced Settings → Grant Types** — confirm `Refresh Token` is
ticked.

Then **Application → Settings → Refresh Token Rotation** — switch **Rotation** on, and set an
**Absolute Expiration**.

This supports the decision to keep the session alive across page refreshes. Rotation means each
refresh token can be used once and replaced; without it a stolen token would be usable
indefinitely.

---

## 6. Create the two users

**User Management → Users → Create User**, twice. Use the `Username-Password-Authentication`
connection, as Quorate's users do.

| User | Email | Role to assign |
|---|---|---|
| Administrator | your admin-only address | `ADMIN` |
| Ordinary user | your everyday address | `USER` |

For each: create the user, open it, go to the **Roles** tab, click **Assign Roles**, and pick one.

**One person, two sign-ins, deliberately.** If a single account held both roles, every token would
carry every permission and routine work would run with administrator authority — the thing having
two roles is meant to prevent.

---

## 7. Record five values

Copy these out. Build plan phases 0, 1, 2 and 5 need them.

| Value | Where to find it | Used for |
|---|---|---|
| Client ID | `ROAD Blogger Admin` → Settings | `VITE_AUTH0_CLIENT_ID` |
| ADMIN user's ID | Users list, the `auth0\|…` column | `road_config.bootstrap_admin_subject` |
| USER's ID | Users list | Reference; that principal is created on first sign-in |
| API Identifier | As you typed it in section 1 | ORDS audience and `VITE_AUTH0_AUDIENCE` |
| Domain | `dev-w22pb5hyqzah8s5o.uk.auth0.com` | `VITE_AUTH0_DOMAIN` |

Two more values are derived from the domain, so there is nothing to copy:

- Issuer: `https://dev-w22pb5hyqzah8s5o.uk.auth0.com/` — **the trailing slash is part of it**
- Key address: `https://dev-w22pb5hyqzah8s5o.uk.auth0.com/.well-known/jwks.json`

**Do not send anyone the Client Secret** of any application here, and do not commit any of these to
git except the domain, Client ID and API Identifier — those three are public and end up inside the
browser bundle anyway.

---

## 8. Verify before writing any code

This is the check that stops section 2 being wrong in a way nobody notices for a week.

Once the application exists, sign in as each user and inspect the token the browser receives. The
quickest way before the React app is built is Auth0's **API → Test** tab, or the browser developer
tools once phase 5 exists.

| Signed in as | The token's `scope` must contain | And must **not** contain |
|---|---|---|
| ADMIN | `session.me.read`, `blog.api`, `road.admin.rw` | — |
| USER | `session.me.read`, `blog.api` | `road.admin.rw` |

Also confirm:

- `iss` is `https://dev-w22pb5hyqzah8s5o.uk.auth0.com/`, with the trailing slash
- `aud` contains `https://api.roadblogger.simongriffiths.io`
- `sub` looks like `auth0|…` and matches the ID recorded in section 7

**If both users get identical tokens, section 2 did not take.** Go back and check both switches.

---

## 9. The test login (needed for build plan phase 8)

Automated tests cannot open a browser, so they need a login for a script.

**Applications → Create Application** → name `ROAD Blogger Test`, type **Machine to Machine
Applications**. When asked which API it may call, choose `ROAD Blogger Admin API` and grant all
three permissions.

Then **ROAD Blogger Test → API Access → ROAD Blogger Admin API → Client Access → Configure** and
confirm the three permissions are granted there. This is the *Client* tab, not *User-Delegated* —
the opposite of the browser application in §5a, and for the opposite reason: a script signs in as
itself.

**This application does have a Client Secret, and needs one.** It is the only real password in this
design. It goes in the environment of whoever runs the tests and never in git.

```bash
export ROAD_AUTH0_DOMAIN=dev-w22pb5hyqzah8s5o.uk.auth0.com
export ROAD_AUTH0_AUDIENCE=https://api.roadblogger.simongriffiths.io
export ROAD_TEST_CLIENT_ID=<the test application's client id>
export ROAD_TEST_CLIENT_SECRET=<its secret>
```

**One thing the tests need in the database.** A token from this application has no person behind it,
so its subject is `<client_id>@clients` rather than `auth0|…`. It will pass ORDS and then be refused
by `begin_request`, which finds no principal — a valid token producing a 401 from inside the
handler. A principal must be seeded for it, in **dev and test only, never production**: a principal
for a credential that lives in CI is a standing back door.

### 9a. A SECOND test login, deliberately narrow

**Two test applications are needed, not one.** An earlier version of this document said one would
do, reasoning that a script can request fewer permissions than it holds. **That is false here**, and
was measured on 2026-08-21: a client-credentials token requested with only `session.me.read` and
`blog.api` came back carrying `road.admin.rw` as well. Auth0 ignored the narrowed request and issued
everything the application was granted.

The only way to obtain a genuinely narrow token is a genuinely narrow application.

**Applications → Create Application** → name `ROAD Blogger Test Viewer`, type **Machine to Machine
Applications**. On **API Access → ROAD Blogger Admin API → Client Access**, grant **only**:

- ☑ `session.me.read`
- ☑ `blog.api`
- ☐ `road.admin.rw` — **must stay unticked**

```bash
export ROAD_TEST_VIEWER_CLIENT_ID=<the viewer application's client id>
export ROAD_TEST_VIEWER_CLIENT_SECRET=<its secret>
```

**Why this is worth a second application rather than a workaround.** This credential is *incapable*
of obtaining an administrative token, however the test is written. A single application plus a
careful test depends on the test staying careful; two applications do not depend on anything.

It is also the only automated proof that ORDS matches the scope at all, rather than admitting any
validly-signed token for the right audience. That has been confirmed by hand with a real USER
sign-in, but a fact confirmed by hand once is not a fact a suite protects.

The runner refuses to run the scope assertions if this token turns out to carry `road.admin.rw` — a
test that cannot fail is worse than an absent one.

## 10. The throwaway API (also phase 8)

Only needed to prove that a token meant for something else is refused.

**Create API** → name `ROAD Blogger Wrong Audience`, identifier
`https://api.roadblogger.invalid/wrong-audience`. **Never register it with ORDS.** Authorise
`ROAD Blogger Test` against it, and set its token lifetime to the minimum so expired-token cases can
be tested by waiting.

```bash
export ROAD_WRONG_AUDIENCE=https://api.roadblogger.invalid/wrong-audience
```

Tokens from it are correctly signed by the same tenant and carry the correct issuer, differing only
in audience — which is exactly the case under test. Without it, that row of the conformance table
skips rather than fails.

**Wrong-issuer is deliberately not covered.** Every token this tenant issues carries the same
issuer, and a token from any other source fails signature validation first — so the assertion would
pass while covering something other than the claim it names. Closing it needs a second Auth0 tenant,
which is not worth standing up for one row. Do not "fix" it with a locally-signed token.

## Summary checklist

- [ ] API created, identifier is the logical name, RS256
- [ ] **RBAC and "Add Permissions in the Access Token" both switched on**
- [ ] Three permissions defined, spelled exactly
- [ ] `USER` and `ADMIN` roles created with the right permissions
- [ ] Single Page Application created, three URL fields set
- [ ] **Application authorised against the API — User-Delegated Access, all three permissions**
- [ ] Refresh token rotation on, with absolute expiration
- [ ] Two users created and assigned one role each
- [ ] Five values recorded
- [ ] **Both users' tokens inspected and different from each other**
- [ ] *(phase 8)* Test application created, **Client Access** granted, secret exported
- [ ] *(phase 8)* **Viewer** test application created, granted ONLY the two lesser permissions
- [ ] *(phase 8)* Principal seeded for `<client_id>@clients` in dev/test only
- [ ] *(phase 8)* Throwaway API created and exported as ROAD_WRONG_AUDIENCE
