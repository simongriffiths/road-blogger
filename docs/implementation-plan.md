# ROAD Blogger Implementation Plan

## Purpose

This document tracks the current MVP build plan and progress.

The plan reflects the 2026-06-01 decisions:

- public website files are hosted outside ADB
- ROAD Blogger is an ADB/ORDS service layer
- development target is the Free ADB tenancy
- deployable analytics work from the earlier build has been backed out
- semantic search over Hugo Markdown content is part of the MVP

## Progress Legend

```text
[ ] Not started
[~] In progress
[x] Complete
[!] Blocked or needs decision
```

## Phase 1: Free ADB Environment

- [x] Run read-only admin preflight with `road_blogger_free_admin`.
- [x] Confirm no ORDS alias collision for `roadblogdev`.
- [x] Create schema `ROAD_BLOGGER_FREE_DEV`.
- [x] Enable ORDS alias `roadblogdev` for the new schema.
- [x] Create SQLcl app connection `road_blogger_free_dev`.
- [x] Verify app connection with `bin/verify-connection.sql`.
- [x] Update `bin/run-sql.sh` dev mapping to the Free ADB app connection.
- [x] Confirm deploy scripts run as the app schema, not admin.

Gate:

- [x] `dev` points to the Free ADB ROAD Blogger schema.
- [x] Quorate schemas and ORDS config remain untouched.

## Phase 2: Baseline Deploy Cleanup

- [x] Back out earlier deployable analytics implementation.
- [x] Remove analytics deployment wiring from create/drop scripts.
- [x] Remove analytics endpoint test wiring.
- [x] Run clean drop/create against the Free ADB dev schema.
- [x] Run existing subscriber contract tests.
- [x] Run endpoint runner where currently applicable.
- [x] Confirm no deploy script references removed analytics objects.

Gate:

- [x] Current baseline deploys cleanly to `ROAD_BLOGGER_FREE_DEV`.

## Phase 3: Site Configuration

- [x] Add `APP_CONFIG` table.
- [x] Add `APP_CONFIG_API` package.
- [x] Add dev seed config.
- [x] Store public base URL.
- [x] Store ORDS site alias.
- [x] Store allowed CORS origins.
- [x] Store endpoint paths.
- [x] Store email sender metadata.
- [x] Store search embedding settings.
- [x] Add SQL contract tests for config lookup and required values.

Gate:

- [x] Site-level config is deployable and test-covered. Business-package refactoring continues in Phase 4 and Phase 6.

## Phase 4: Public Endpoint URL Refactor

- [x] Refactor subscribe endpoint to target shallow path `/subscribe`.
- [x] Refactor confirm endpoint to target shallow path `/confirm`.
- [x] Refactor unsubscribe endpoint to target shallow path `/unsubscribe`.
- [x] Decide whether to keep legacy compatibility aliases.
- [x] Update Hugo subscribe integration.
- [x] Update endpoint tests.
- [x] Update API docs if implementation differs from `docs/api-contract.md`.

Gate:

- [x] Public subscriber lifecycle works through the shallow endpoint contract.

## Phase 5: Transactional Email Queue

- [x] Add `EMAIL_QUEUE` table.
- [x] Add indexes for queue processing.
- [x] Extend `sub_email` with enqueue and queue processing APIs.
- [x] Change `sub_api.subscribe` to enqueue confirmation email.
- [x] Ensure subscribe does not call SMTP synchronously.
- [x] Add `JOB_PROCESS_EMAIL_QUEUE`.
- [x] Add retry/failure handling.
- [x] Add SQL contract tests.
- [x] Add operational queries/status view.

Gate:

- [x] Subscribe returns quickly and creates a pending email queue row.
- [x] Queue processor marks rows `SENT` or `FAILED` visibly.

## Phase 6: Analytics Rebuild

- [x] Recreate `ANALYTICS_EVENTS` for the revised model.
- [x] Recreate analytics package using `APP_CONFIG` origins.
- [x] Recreate `/analytics/pageview` ORDS endpoint.
- [x] Add aggregate analytics views.
- [x] Add reusable static-site JavaScript snippet.
- [x] Add SQL contract tests.
- [x] Add endpoint tests.
- [x] Add CORS tests for allowed/disallowed origins.
- [x] Add protected reporting endpoints over aggregate views.

Gate:

- [x] Analytics is best-effort, no-cookie, no-identity, and config-driven.

## Phase 7: Semantic Site Search

- [x] Verify Free ADB vector feature support.
- [x] Confirm embedding provider/model.
- [x] Add `SITE_SEARCH_IMPORT_RUNS`.
- [x] Add `SITE_PAGES`.
- [x] Add `SITE_PAGE_CHUNKS`.
- [x] Add `site_search_api`.
- [x] Add chunking logic.
- [x] Add embedding generation.
- [x] Add vector index.
- [x] Add public `/search` endpoint.
- [x] Add SQL contract tests.
- [x] Add endpoint tests.

Gate:

- [x] Search returns page-level results from indexed Hugo Markdown content.

## Phase 8: Hugo Markdown Indexer

- [x] Create indexer script.
- [x] Parse front matter.
- [x] Skip drafts.
- [x] Skip future-dated content unless configured.
- [x] Derive canonical URL paths.
- [x] Normalize body text.
- [x] Compute stable content hashes.
- [x] Upload through generated SQL and `bin/run-sql.sh`.
- [x] Mark missing pages stale.
- [x] Add fixture-based tests.

Gate:

- [x] Published Hugo content can be indexed without SQL*Loader or thick client dependencies.

## Phase 9: Static Site Search Integration

- [x] Add reusable Hugo search partial.
- [x] Add browser JavaScript that calls `/search?query=...`.
- [x] Add optional Hugo `/search/` content page.
- [x] Add search shortcode wrapper.
- [x] Add loading, empty, and error states.
- [x] Add static snippet test.

Gate:

- [x] Static Hugo page can call the ROAD Blogger search endpoint and render returned links.

## Phase 10: Minimal Admin/Status

- [x] Decide admin authentication model.
- [x] Add `/admin/status`.
- [x] Add `/admin/reports/subscribers/summary`.
- [x] Add `/admin/reports/email-queue/summary`.
- [x] Add `/admin/reports/analytics/daily`.
- [x] Add `/admin/reports/search/status`.
- [x] Add unauthenticated rejection tests.
- [x] Defer full admin UI until backend status APIs are stable.

Gate:

- [x] Admin/status endpoints expose operational state and are protected.

## Phase 11: End-To-End Validation

- [x] Static site can call subscribe endpoint.
- [x] Confirmation email is queued and processed.
- [x] Confirm link works.
- [x] Unsubscribe link works.
- [x] Analytics event is recorded.
- [x] Hugo content is indexed.
- [x] Search returns expected result.
- [x] Admin/status endpoints report expected state.
- [ ] Dynamic paths bypass front-door cache.
- [ ] Public site still renders without ADB availability.

Gate:

- [~] MVP is ready for a real static-site integration trial.

## Phase 12: Analytics Multi-Domain Source Context

- [x] Decide not to add browser-supplied `site_code`, `site_env`, or tenant identifiers to pageview payloads.
- [x] Capture request `Host` and `X-Forwarded-Host` in `ANALYTICS_EVENTS`.
- [x] Preserve existing `Origin` capture and exact CORS allowlist matching.
- [x] Add source-aware page rollup view for multi-domain reporting.
- [x] Add protected reporting endpoint for source-aware page views.
- [x] Provide an upgrade script for already-built schemas.
- [x] Run schema upgrade against Free ADB dev.
- [x] Run analytics SQL contract test against Free ADB dev.
- [x] Run hosted analytics endpoint test with allowed and disallowed origins.
- [~] Validate direct ORDS mode from managed public origins.
- [ ] Validate Cloudflare/front-door routed mode when dynamic path routing is configured.

Gate:

- [~] Pageviews from multiple owned domains can be captured by one schema and separated by source context in reporting.

## Phase 13: Analytics Session Page Counts

- [x] Decide to use `sessionStorage`, not cookies or `localStorage`.
- [x] Generate anonymous browser session IDs client-side.
- [x] Capture session start timestamp and page sequence in the pageview payload.
- [x] Store session fields in `ANALYTICS_EVENTS`.
- [x] Add session index and session rollup view.
- [x] Add protected reporting endpoint for session rollups.
- [x] Provide an upgrade script for already-built schemas.
- [x] Run schema upgrade against Free ADB dev.
- [x] Run analytics SQL contract test against Free ADB dev.
- [x] Copy updated analytics snippet into the live Hugo site.
- [ ] Validate pages-per-session capture from `elvirasjournal.io`.

Gate:

- [ ] Multiple pageviews in one browser session can be counted without cookies or long-term visitor tracking.

## Open Decisions

These are tracked in more detail in `docs/open-decisions.md`.

- [x] Subscribe content type: `text/plain` JSON for browser integrations.
- [x] Short search query behaviour: `400`.
- [x] Admin auth model.
- [x] Embedding provider/model.
- [x] Vector index type and dimensions.
- [x] Legacy endpoint alias strategy.
- [ ] First front-door/static-host routing provider.

## Current Next Step

Run `db/setup/upgrade_analytics_session_context.sql` against the deployed dev schema, then validate session page counts from a live static site.
