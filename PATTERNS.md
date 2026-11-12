Website statistics, subscriptions and search for static sites, served from ORDS on Oracle ADB. Collects the live statistics for simongriffiths.io, and signs in through Auth0.

The rules for this file are in `road-atlas/patterns/SPEC.md`. Check it with
`../road-atlas/bin/check-patterns.sh .`

Much of this repository is a copy of road-kit, and its role administration screens come from
road-cal. Patterns that are unchanged from road-kit are catalogued there, not here. Each entry
below that extends a road-kit pattern names the road-kit slug in its Notes.

This is the only live system in the estate (road-atlas ledger F-06). The statistics it holds
can't be collected again, so treat any change to the pageview path as a change to production.

## Database

### Pageview reports by session and by source site
- **Slug:** pageview-report-views
- **Summary:** Views that roll raw pageview events up into daily views, top pages, referrers, countries and anonymous sessions with pages per session. One view groups pages by the site that sent them, so a single schema can collect for several domains and still report on each.
- **Location:** `db/views/v_analytics_daily_views.create.sql`, `db/views/v_analytics_top_pages.create.sql`, `db/views/v_analytics_source_pages.create.sql`, `db/views/v_analytics_sessions.create.sql`, `db/views/v_analytics_referrers.create.sql`, `db/views/v_analytics_countries.create.sql`, `api/modules/admin/module.create.sql`, `docs/analytics.md`
- **Status:** in-use
- **Notes:** The source site is taken from request headers the server captures, not from anything the browser sends (see `cookie-free-pageview-beacon`). The admin statistics page reads these views through protected endpoints.

### Subscriber erasure that still blocks re-subscription
- **Slug:** erasure-with-suppression-hash
- **Summary:** A right-to-erasure request deletes the subscriber and their personal data, but keeps a hash of the email address on a suppression list so the address can't be signed up again. Send history is kept with the personal link removed. A second procedure returns the consent record as JSON.
- **Location:** `db/package_specs/sub_gdpr.pks`, `db/package_bodies/sub_gdpr.pkb`, `db/tables/suppression_list.sql`, `api/modules/admin/module.create.sql`
- **Status:** experimental
- **Notes:** The admin endpoints that call it require a database permission as well as an Auth0 scope.

## API (ORDS)

### Allowed browser origins kept in configuration
- **Slug:** config-origin-allowlist
- **Summary:** The browser origins allowed to call a public endpoint are a JSON list in a configuration table. The handler compares the request's `Origin` exactly, echoes back only a matched origin, refuses an unlisted one with 403, and always sends `Vary: Origin`. No wildcards.
- **Location:** `db/package_specs/app_config.pks`, `db/package_bodies/app_config.pkb`, `db/tables/app_config.sql`, `db/setup/configure_managed_origins.sql`, `api/modules/analytics/module.create.sql`
- **Status:** in-use
- **Notes:** Adding a site means adding its origin to the list, with no code change. Needed whenever a static site on another host calls ORDS directly rather than through a front door on its own domain.

## Auth and security

### Auth0 as the identity provider for ORDS, in production
- **Slug:** auth0-ords-production
- **Summary:** ORDS checks Auth0-issued tokens, and each protected module's privilege requires an Auth0 scope instead of an ORDS role. The deploy script derives the token issuer and Auth0's public key address from the tenant domain alone, and has no defaults. The session endpoint reads the issuer and audience from the schema's own ORDS JWT profile, because there is no local token issuer to ask.
- **Location:** `bin/render-auth-config.sh`, `deploy/create/80_standalone.sql.tmpl`, `db/package_bodies/session_api.pkb`, `test/endpoint/auth-config.endpoint.sh`, `docs/how-authentication-works.md`, `planning/auth0-manual-setup.md`
- **Status:** in-use
- **Notes:** Extends road-kit's `auth-provider-profiles`, the external OIDC position of its switch. The roles and permissions model is road-kit's `road-rbac`, unchanged, and the ported endpoint tests pass without edits. `auth-config.endpoint.sh` checks the public key address the database actually holds, because a wrong one makes every request fail with a 401 that looks like a bad token. `docs/how-authentication-works.md` explains the whole flow for someone new to OAuth.

### Adding the identity tables to a schema that already holds data
- **Slug:** identity-install-existing-schema
- **Summary:** Installs road-kit's identity and permission tables into a running application schema by calling the existing per-table create scripts in dependency order. It writes no table definitions of its own, so a later rebuild from empty creates the same tables.
- **Location:** `db/setup/install_road_identity.sql`
- **Status:** in-use
- **Notes:** Needed because the full deploy creates every table and fails on the first one that already exists (ORA-00955). This is the route for moving any existing app onto road-kit's identity model without a rebuild.

## UI

### Auth0 sign-in for a React admin app, kept apart from permissions
- **Slug:** auth0-react-session
- **Summary:** The React admin app signs in through Auth0's React SDK, which holds the token. A separate session context fetches `/session/me/` once and shares what the signed-in person may do, as recorded in the database. It reloads when the person changes, and a switch-account control makes Auth0 ask for credentials again. Route guards check sign-in and individual permissions.
- **Location:** `blog_admin/src/config/auth0.ts`, `blog_admin/src/context/AuthContext.tsx`, `blog_admin/src/context/SessionContext.tsx`, `blog_admin/src/components/RequireAuth.tsx`, `blog_admin/src/components/RequirePermission.tsx`, `blog_admin/src/pages/CallbackPage.tsx`, `blog_admin/src/api/client.ts`
- **Status:** in-use
- **Notes:** Extends road-kit's `react-auth-shell`, which signs in against the local token issuer. quorate holds an earlier Auth0 single-page app flow (road-atlas ledger L-01). `RequirePermission` is not yet used on every screen. Built before ADR 01 made shadcn/ui the default, so it uses CSS modules and Radix directly.

### Screens to administer roles and permissions
- **Slug:** role-admin-screens
- **Summary:** React screens to define roles, choose the permissions each role carries, and grant roles to people. Whether a role or permission is reserved comes from a flag the server returns, not from its name, and the logic sits in plain functions that are tested without rendering.
- **Location:** `blog_admin/src/admin/permissions.ts`, `blog_admin/src/admin/permissions.test.ts`, `blog_admin/src/admin/api.ts`, `blog_admin/src/admin/components/AdminPage.tsx`, `blog_admin/src/admin/components/RolesPanel.tsx`, `blog_admin/src/admin/components/PrincipalsPanel.tsx`, `blog_admin/src/admin/components/RolePermissionsDialog.tsx`, `api/modules/access/module.create.sql`
- **Status:** in-use
- **Notes:** Ported from road-cal, which holds the original. road-kit has the admin API (`road-rbac`) but no screens. When road-cal is catalogued, decide which repo owns this slug and point the other at it. Role display names are data, so a bilingual deployment can label roles in either language.

## AI

### Semantic search over a static site's content
- **Slug:** semantic-site-search
- **Summary:** Published pages are split into chunks and stored with embeddings that the database generates itself, under an HNSW vector index. A public `GET /search` endpoint embeds the query and returns the nearest pages by cosine distance, with no generated answers. Each import is recorded as a run, and unchanged pages are skipped by content hash.
- **Location:** `db/tables/site_pages.sql`, `db/tables/site_page_chunks.sql`, `db/tables/site_search_import_runs.sql`, `db/indexes/idx_site_page_chunks_embedding_hnsw.create.sql`, `db/package_specs/site_search_api.pks`, `db/package_bodies/site_search_api.pkb`, `api/modules/subscriber/module.create.sql`, `integrations/hugo/static/js/search.js`, `docs/site-search.md`
- **Status:** demo
- **Notes:** road-ks copied this design and adds keyword search, relational filters and a multilingual model (road-atlas ledger L-05). road-ks takes copies and never shares objects with this schema, because this one is live. The `/search` handler sits in the subscriber module file. Needs `onnx-embedding-model-install`.

### Loading an embedding model into the schema
- **Slug:** onnx-embedding-model-install
- **Summary:** A script that loads an ONNX text embedding model into the application schema with `DBMS_VECTOR`, separately from the normal deploy, so ordinary drop-and-create cycles don't reload a large file. A manifest pins the source file, its revision and checksum, and the metadata the database needs to treat the model as an embedding function.
- **Location:** `bin/install-embedding-model.sh`, `models/all-minilm-l6-v2.manifest.json`, `models/README.md`
- **Status:** demo
- **Notes:** `docs/site-search.md` names a different model (Oracle's prebuilt `all_MiniLM_L12_v2`) from the manifest (`all-MiniLM-L6-v2`). Check which one is deployed before reusing either. road-ks reuses the script (road-atlas ledger L-05).

## Integration (email, webhooks, external services)

### Cookie-free pageview beacon from a static site
- **Slug:** cookie-free-pageview-beacon
- **Summary:** A small script on every page of a static site posts one pageview after the page loads, using `sendBeacon` with a `fetch` fallback. It sends JSON as `text/plain` so the browser skips the cross-origin preflight. It keeps an anonymous session id and page count in `sessionStorage`, and sets no cookies. The ORDS handler records the event with request headers the server captures, such as country and host, and always returns 204, so a failure never affects the page.
- **Location:** `integrations/hugo/static/js/analytics.js`, `integrations/hugo/layouts/partials/analytics.html`, `api/modules/analytics/module.create.sql`, `db/package_specs/blog_analytics_api.pks`, `db/package_bodies/blog_analytics_api.pkb`, `db/tables/analytics_events.sql`, `docs/analytics.md`
- **Status:** in-use
- **Notes:** simongriffiths.io carries a copy of this script, and it is the only path by which the live statistics exist (road-atlas ledger L-04). Nothing tests that contract, and every way it breaks is silent: if the endpoint setting is missing, the script falls back to a relative path that goes nowhere. Allowed origins come from `config-origin-allowlist`.

### Double opt-in subscription
- **Slug:** double-opt-in-subscribe
- **Summary:** A public subscribe endpoint checks a honeypot field and stores the subscriber as pending. A confirmation link with an expiring token activates them, and every email carries an unsubscribe token. Unsubscribing adds the address to a suppression list, and a scheduled job purges subscriptions that were never confirmed.
- **Location:** `db/package_specs/sub_api.pks`, `db/package_bodies/sub_api.pkb`, `db/tables/subscribers.sql`, `db/tables/suppression_list.sql`, `api/modules/subscriber/module.create.sql`, `db/scheduler/scheduler_jobs.sql`, `integrations/hugo/static/js/subscribe.js`, `integrations/hugo/layouts/partials/subscribe-form.html`
- **Status:** experimental
- **Notes:** Passes its SQL contract tests (`test/contract/subscriber_module.sql`). Not known to be in live use. `rate_limit_log` and its purge job exist, but no package writes to the table yet.

### Email queue written in the same transaction
- **Slug:** transactional-email-queue
- **Summary:** A request that needs to send email, such as a confirmation, writes a row to an email queue inside its own transaction, so the email exists only if the request commits. A scheduler job sends due rows through OCI Email Delivery over SMTP. A failed row is retried later, with the wait doubling each time up to 32 minutes.
- **Location:** `db/package_specs/sub_email.pks`, `db/package_bodies/sub_email.pkb`, `db/tables/email_queue.sql`, `db/scheduler/scheduler_jobs.sql`, `db/setup/configure_email_delivery.sql`, `db/setup/oci_email_prereqs.sql`, `docs/transactional-email-queue.md`, `docs/email-delivery-setup.md`
- **Status:** experimental
- **Notes:** The same idea as quorate's `transactional-publish-queue`. road-kit's after-commit event outbox (road-atlas ledger RK-12) would be the general form.

### Newsletter sends paced under a daily cap, with click and open tracking
- **Slug:** paced-newsletter-send
- **Summary:** Queuing a newsletter copies the active subscribers into a recipient list and registers every link. A scheduler job sends as many as the day's allowance permits, holding back room for transactional email under OCI's free limit of 100 a day. Links are rewritten through a click redirect endpoint and each email carries an open-tracking pixel.
- **Location:** `db/package_specs/sub_newsletter.pks`, `db/package_bodies/sub_newsletter.pkb`, `db/tables/newsletter_sends.sql`, `db/tables/send_recipients.sql`, `db/tables/link_registry.sql`, `db/tables/click_events.sql`, `db/tables/open_events.sql`, `api/modules/subscriber/module.create.sql`
- **Status:** experimental
- **Notes:** The daily cap is a constant in the package specification. The click and pixel endpoints are in the `tracker` module, defined in the subscriber module file.

## Deployment and tooling

### Indexing Markdown content through generated SQL
- **Slug:** markdown-content-indexer
- **Summary:** A Node script reads a Hugo site's Markdown, parses YAML or TOML front matter, works out each page's public address, normalises and hashes the text, and writes a SQL script that calls the search package. The SQL runs through `run-sql.sh`, so there is no SQL*Loader or other client to install. Pages that disappear from the source are marked stale.
- **Location:** `bin/index-hugo-content.mjs`, `bin/index-hugo-content.sh`, `test/indexer/index-hugo-content.sh`, `docs/hugo-indexing.md`
- **Status:** demo
- **Notes:** Uses the same generate-then-run approach as road-kit's `spa-from-database` upload. Feeds `semantic-site-search`.

## Testing

### Endpoint tests with Auth0 machine tokens
- **Slug:** auth0-m2m-test-tokens
- **Summary:** The endpoint test runner gets real tokens from Auth0 with a machine-to-machine login, and gets a second, narrower token by asking for fewer scopes. A role separation test uses both to show that a request is refused by ORDS for lacking a scope and by the database for lacking a permission, and that the full token still works.
- **Location:** `bin/get-test-token.sh`, `bin/run-endpoint-tests.sh`, `test/endpoint/role-separation.endpoint.sh`, `test/endpoint/auth-conformance.endpoint.sh`
- **Status:** in-use
- **Notes:** Extends road-kit's `endpoint-test-suite`, whose tokens come from the local token issuer. This is the Auth0 token path that quorate still has to build before its switch (road-atlas ledger D-01). Each run uses machine tokens from the Auth0 free plan's monthly allowance (ledger F-01). Tests that need a token skip, rather than pass, when none is configured.
