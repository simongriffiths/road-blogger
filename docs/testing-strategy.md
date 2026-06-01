# Testing Strategy

## Purpose

This document defines product-level testing for ROAD Blogger.

The ROAD framework testing strategy remains in `spec/automated-testing-strategy-v1.md`. This document names the tests needed for this product.

## Test Layers

```text
SQL contract tests
Endpoint tests
Indexer tests
Frontend snippet tests
Operational smoke tests
```

## SQL Contract Tests

Existing:

- `test/contract/subscriber_module.sql`
- `test/contract/app_config_module.sql`
- `test/contract/email_queue_module.sql`
- `test/contract/analytics_module.sql`
- `test/contract/site_search_module.sql`

Required coverage:

- subscribe creates/updates subscriber correctly
- subscribe creates email queue row
- subscribe does not send SMTP synchronously
- queue processor marks sent/failed
- analytics accepts valid event
- analytics rejects disallowed origin
- config lookup returns expected values
- search upsert creates page/chunk rows
- unchanged page is not rechunked
- changed page is rechunked
- stale page is excluded from search

## Endpoint Tests

Existing endpoint runner:

```text
bin/run-endpoint-tests.sh
```

Required public endpoint tests:

- `POST /subscribe`
- `GET /confirm?token=...`
- `GET /unsubscribe?token=...`
- `POST /analytics/pageview`
- `GET /search?query=...`

Required admin/status endpoint tests:

- unauthenticated admin request is rejected
- authenticated status request succeeds, once auth is defined

Endpoint tests require `ROAD_ORDS_HOST`.

## CORS Tests

Required:

- configured origin accepted
- unconfigured origin rejected
- analytics simple request succeeds without preflight
- subscribe direct cross-origin behaviour matches the chosen content type

## Hugo Indexer Tests

Existing:

- `test/indexer/index-hugo-content.sh`

Test with fixture content:

- published post included
- draft excluded
- future-dated post excluded unless configured
- explicit `url` front matter respected
- title and description parsed
- tags/categories parsed
- content hash stable
- changed content changes hash
- generated SQL is valid enough for SQLcl execution

## Search Quality Smoke Tests

Use small deterministic fixtures.

Required:

- query returns expected page in top results
- stale page is not returned
- result has title, URL, snippet, score
- limit parameter is capped
- empty/short query behaviour matches API contract

## JavaScript Snippet Tests

Required:

- analytics script syntax check
- subscribe script syntax check
- search script syntax check
- endpoint URL is configurable
- analytics uses `sendBeacon` when available
- analytics falls back to `fetch` keepalive
- search script renders returned links
- snippet failure does not throw uncaught errors

## Static Checks

Run:

```bash
git diff --check
```

Add equivalent checks as new scripts are created.

## Manual Acceptance

Before production:

- deploy static site
- submit subscribe form
- receive confirmation email
- confirm subscription
- record analytics pageview
- run search from public site
- verify admin/status data
