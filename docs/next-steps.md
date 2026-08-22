# ROAD Blogger Next Steps

## Current Product Direction

ROAD Blogger is now a service add-on for externally hosted static sites.

The public website is expected to be hosted by GitHub Pages, Cloudflare Pages, OCI Object Storage static website hosting, or another static host. ROAD Blogger provides ADB/ORDS-backed services for subscribe/unsubscribe, transactional email, analytics, semantic search, and admin/status APIs.

## Immediate Design Work

1. Replace hardcoded endpoint paths and origins with per-site config.
2. Decide the short internal ORDS base path for the current dev site.
3. Document the front-door routing contract for clean public URLs.
4. Decide whether the first public deployment uses same-origin front-door routing or direct cross-origin ORDS calls.
5. Resolve open API contract decisions in `docs/api-contract.md`.

## MVP Implementation Order

1. Update documentation and tests to reflect external static-site hosting.
2. Refactor public endpoint URL paths to use the site configuration contract.
3. Change analytics and subscribe snippets to support configurable endpoints.
4. Validate and rebuild analytics against the revised config model.
5. Add semantic search data model and package API.
6. Add Hugo Markdown indexing script using the existing SQLcl deployment pattern.
7. Add public search endpoint.
8. Add minimal admin/status APIs.
9. Run full SQL contract and hosted endpoint validation.

## Known Work

- Replace hardcoded domain values in `sub_email`, `sub_newsletter`, subscribe snippets, and the future analytics package with `APP_CONFIG_API` lookups.
- Ensure the rebuilt analytics module uses configured allowed origins rather than placeholder constants.
- Update endpoint tests for shallow URL conventions.
- Review suppression-list erasure semantics. The imported draft stores `[erased]` as the raw email after GDPR erasure, so uniqueness and future suppression checks need a deliberate hash-first design.
- Review scheduler creation. Imported scheduler jobs are enabled immediately on deploy; that may be too aggressive before SMTP and configuration are verified.
- Add admin/status visibility for `EMAIL_QUEUE` after the admin API model is decided.
- Admin auth is decided: Auth0 + ORDS scope + database permission (`docs/how-authentication-works.md`). Replaced ORDS first-party auth in `build-plan-01-auth0-adoption.md`.
- Design the admin API before expanding the React admin UI.
- Add semantic search contract tests.
- Add endpoint tests for `/search`.

## Search-Specific Work

- Parse Hugo Markdown files, including front matter.
- Exclude drafts and unpublished content.
- Compute a stable content hash per published page.
- Upsert page metadata and body text into ADB.
- Rechunk only changed pages.
- Generate embeddings for changed chunks.
- Add a vector index once the ADB version and embedding dimensions are confirmed.
- Return page-level search results, not generated answers.

## Backport Candidates To ROAD

- Generic SQLcl-backed content upload helper
- More flexible app/site config convention
- Endpoint-test runner with optional auth
- Database-backed app configuration conventions
- Admin-first app scaffold conventions
