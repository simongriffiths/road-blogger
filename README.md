# ROAD Blogger

ROAD Blogger is a small Oracle ADB + ORDS service layer for static websites.

It is intended to add subscriber management, email workflows, lightweight analytics, and semantic site search to an existing site hosted elsewhere, such as GitHub Pages, Cloudflare Pages, or another static host.

The public website files are not hosted by ROAD Blogger. The website remains a normal static site. ROAD Blogger owns the database-backed functions that the site calls.

## Product Boundary

ROAD Blogger provides:

- public subscribe and unsubscribe endpoints
- queued transactional email for subscription confirmation
- privacy-conscious page analytics
- semantic search over published Hugo content
- protected admin/status APIs
- a minimal admin UI, which may still be hosted from ORDS-backed assets

ROAD Blogger does not provide:

- public website hosting
- a CMS
- a live website crawler
- a chatbot or generated-answer RAG assistant in the MVP
- a full multi-tenant SaaS control plane

## Runtime Shape

```text
Static site host
  GitHub Pages / Cloudflare Pages / other host
  serves HTML, CSS, JS, images, RSS, sitemap

ADB + ORDS
  stores subscribers, analytics, email queue, page index, embeddings
  serves public service endpoints and protected admin APIs
```

Clean public URLs can be provided by a front door such as Cloudflare or another host/proxy that supports path routing:

```text
https://example.com/                  -> static site host
https://example.com/posts/...          -> static site host
https://example.com/subscribe          -> ADB ORDS
https://example.com/unsubscribe        -> ADB ORDS
https://example.com/analytics/pageview -> ADB ORDS
https://example.com/search             -> ADB ORDS
```

The internal ORDS paths should remain short and conventional:

```text
/ords/<site-alias>/subscribe
/ords/<site-alias>/unsubscribe
/ords/<site-alias>/analytics/pageview
/ords/<site-alias>/search
/ords/<site-alias>/api/...
```

## Layout

```text
bin/                 ROAD shell runners and deployment utilities
db/                  database artifacts
api/modules/         ORDS module definitions
deploy/create/       ordered deployment scripts
deploy/drop/         ordered teardown scripts
test/endpoint/       HTTP endpoint tests
test/contract/       SQL contract tests
blog_admin/          React admin SPA scaffold
integrations/hugo/   Hugo snippets and future indexing helpers
docs/                product docs, design notes, and operating guides
road.config          local app identity and ORDS base path config
```

## Current State

This repo has working foundations, but the product direction has changed.

Validated locally:

- clean dev schema drop/create
- subscriber SQL contract tests
- endpoint test scripts syntactically checked

Not yet complete:

- hosted endpoint validation
- transactional email queue implementation
- site configuration model
- analytics implementation under the revised config/URL model
- semantic search tables/packages/indexer
- production CORS/front-door configuration
- admin UI: `RequirePermission` wired into screens (server-side permission checks landed in `build-plan-01-auth0-adoption.md` phase 9; see `docs/how-authentication-works.md`)

The branch currently has local commits that have not been pushed. Do not push unless explicitly requested.

## Documentation

Start with:

- [Product Requirements](docs/prd.md)
- [MVP Specification](docs/mvp-spec.md)
- [API Contract](docs/api-contract.md)
- [Architecture](docs/architecture.md)
- [Site Configuration](docs/site-configuration.md)
- [Email Delivery Setup](docs/email-delivery-setup.md)
- [Deployment](docs/deployment.md)
- [Implementation Plan](docs/implementation-plan.md)
- [Data Model](docs/data-model.md)
- [Analytics](docs/analytics.md)
- [Transactional Email Queue](docs/transactional-email-queue.md)
- [Semantic Site Search](docs/site-search.md)
- [Hugo Content Indexing](docs/hugo-indexing.md)
- [Security And Privacy](docs/security-and-privacy.md)
- [Operations](docs/operations.md)
- [Testing Strategy](docs/testing-strategy.md)
- [Open Decisions](docs/open-decisions.md)
- [Hardening Checklist](docs/hardening-checklist.md)

Framework-level ROAD specs remain in `spec/` as reference material only. They are not the active ROAD Blogger product requirements.
