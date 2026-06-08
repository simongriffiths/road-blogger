# ROAD Blogger Product Requirements

## Purpose

ROAD Blogger provides database-backed services for static websites.

The initial target is a Hugo-generated blog hosted outside Oracle ADB, most likely on GitHub Pages or another static hosting platform. ROAD Blogger adds subscription management, queued email, analytics, and semantic search using Oracle ADB and ORDS.

## Problem

Static websites are cheap, fast, cacheable, and simple to operate, but they usually lack good first-party backend functions:

- newsletter subscription with double opt-in
- transactional email workflows
- privacy-conscious analytics
- searchable content index
- admin/status visibility

Hosted SaaS products can provide these functions, but they fragment ownership of data and often add tracking, cookies, or operational complexity.

ROAD Blogger should provide these functions as a small Oracle-backed add-on that can be attached to an existing static site.

## Goals

- Keep the public site static-hosted and cacheable.
- Add useful dynamic functions without adding a custom middleware server.
- Use Oracle ADB for durable state, PL/SQL business logic, ORDS APIs, scheduler jobs, and vector search.
- Keep public endpoints shallow and easy to route from a front door.
- Keep privacy expectations clear: no cookies, no login dependency for analytics, no subscriber linkage in page analytics.
- Keep deployment compatible with ROAD's existing SQLcl-based tooling.

## Non-Goals

- ROAD Blogger is not a public website host.
- ROAD Blogger is not a CMS.
- ROAD Blogger is not a live website crawler.
- ROAD Blogger is not a full multi-tenant SaaS product.
- ROAD Blogger does not provide chatbot/RAG answer generation in the MVP.
- ROAD Blogger does not require SQL*Loader or Oracle thick client libraries for content indexing.

## Users

Primary user:

- A site owner or developer running one or more static websites and wanting first-party subscriber, analytics, and search functions.

Secondary user:

- A developer evaluating ROAD patterns for ADB + ORDS service modules.

## Hosting Model

The website is hosted externally.

Examples:

```text
GitHub Pages
Cloudflare Pages
OCI Object Storage static website hosting
Netlify
Other static host
```

ROAD Blogger is deployed to an ADB schema and exposed through ORDS.

Clean public URLs are achieved by a front door where available:

```text
/subscribe          -> ORDS subscribe endpoint
/unsubscribe        -> ORDS unsubscribe endpoint
/analytics/pageview -> ORDS analytics endpoint
/search             -> ORDS search endpoint
/admin              -> admin UI/API
```

Direct cross-origin ORDS calls must also be possible for simpler deployments that do not have path routing.

## Schema Model

The preferred model is one schema per website/application.

Each site schema owns:

- subscribers
- suppression list
- email queue
- newsletter/send tracking
- analytics events
- search pages and chunks
- embeddings
- ORDS modules
- site configuration

This avoids `SITE_ID` filtering throughout the application tables.

If combined reporting is needed later, a separate reporting schema can expose read-only `UNION ALL` views across site schemas.

## MVP Scope

### Subscribe And Unsubscribe

- Static site embeds a form or snippet.
- Submit calls the subscribe endpoint.
- Subscribe records consent and creates a pending subscriber.
- Confirmation email is queued, not sent synchronously.
- Confirm and unsubscribe links are handled by ORDS.

### Transactional Email Queue

- Subscribe endpoint enqueues confirmation email.
- Scheduler job processes pending email rows.
- Failures are visible and retryable.
- Missing SMTP configuration in dev/test must not make subscribe slow or opaque.

### Analytics

- Static pages include a tiny non-blocking JavaScript snippet.
- Pageview events are sent after load.
- Snippet prefers `navigator.sendBeacon()`.
- Snippet falls back to `fetch(..., { keepalive: true })`.
- Endpoint returns `204 No Content`.
- No cookies, login identity, or subscriber linkage.

### Semantic Site Search

- Hugo Markdown files are the source of searchable content.
- A ROAD indexing script parses Markdown and front matter.
- Upload uses SQLcl via `bin/run-sql.sh`, following the existing trusted deployment pattern.
- ADB stores page metadata, body text, chunks, and embeddings.
- Search endpoint returns ranked page results.
- MVP does not generate answers.

### Admin/Status

MVP admin can be minimal.

Required visibility:

- active/pending subscriber counts
- recent subscription activity
- email queue status and failures
- analytics daily/top-page views
- search index status

## Public Endpoint Shape

Preferred clean public paths:

```text
/subscribe
/unsubscribe
/analytics/pageview
/search
/admin
```

Preferred internal ORDS shape:

```text
/ords/<site-alias>/subscribe
/ords/<site-alias>/unsubscribe
/ords/<site-alias>/analytics/pageview
/ords/<site-alias>/search
/ords/<site-alias>/api/...
```

The internal paths should stay shallow by using short ORDS module base paths and simple templates. This should not require non-standard ORDS routing.

## Privacy Requirements

- No analytics cookies.
- No analytics cookies or `localStorage`.
- Anonymous `sessionStorage` may be used for session-level page counts.
- No analytics login dependency.
- No analytics subscriber identity linkage.
- Store only request metadata needed for operational analytics.
- Subscription consent records must be retained.
- Erasure must remove raw personal data while preserving suppression safety.

## Acceptance Criteria

- A static Hugo site can call ROAD Blogger endpoints while remaining hosted outside ADB.
- Subscribe returns quickly even when email sending is delayed.
- Confirmation email is processed by scheduler queue.
- Analytics events are best-effort and never block page rendering.
- Hugo Markdown content can be uploaded without SQL*Loader.
- Search endpoint returns useful page results from uploaded content.
- Site-specific origins and endpoint URLs are configurable.
- The product can be installed once per site schema.
