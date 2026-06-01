# ROAD Blogger Architecture

## Purpose

This document defines the target architecture for ROAD Blogger after the static-site hosting pivot.

ROAD Blogger is an Oracle ADB + ORDS service layer for externally hosted static sites. It does not host the public website files.

## System Context

```text
Reader browser
  -> Static site host
  -> Front door route for dynamic paths
  -> ORDS
  -> ADB site schema

Developer / CI
  -> Hugo build and publish
  -> ROAD Hugo indexer
  -> SQLcl
  -> ADB site schema

DBMS_SCHEDULER
  -> email queue processing
  -> retention and maintenance jobs
```

## Runtime Components

### Static Site Host

Owns the public website files:

- HTML
- CSS
- JavaScript
- images
- RSS
- sitemap

Expected hosts include GitHub Pages, Cloudflare Pages, OCI Object Storage static website hosting, Netlify, or equivalent.

The public website must render without ADB or ORDS being available.

### Front Door

Optional but preferred.

Responsibilities:

- serve or route the bare public domain
- route dynamic paths to ORDS
- apply HTTPS certificates
- bypass cache for dynamic endpoints
- keep static pages/assets cacheable

Example clean route mapping:

```text
/subscribe          -> /ords/<site>/subscribe
/confirm            -> /ords/<site>/confirm
/unsubscribe        -> /ords/<site>/unsubscribe
/analytics/pageview -> /ords/<site>/analytics/pageview
/search             -> /ords/<site>/search
/admin              -> /ords/<site>/admin or /ords/<site>/api/...
```

### ORDS

ORDS exposes public and protected HTTP endpoints.

Public endpoints:

- subscribe
- confirm
- unsubscribe
- analytics pageview
- search

Protected endpoints:

- admin/status APIs
- future newsletter/admin operations

ORDS handlers should remain thin and delegate business logic to PL/SQL packages.

### ADB Site Schema

Each website/application gets its own schema.

The site schema owns:

- subscribers
- suppression list
- email queue
- analytics events
- search pages/chunks
- vectors
- ORDS modules
- site configuration

This avoids multi-tenant `site_id` filtering in core tables.

### Optional Reporting Schema

Cross-site reporting can be added later through a separate read-only schema.

The reporting schema can expose `UNION ALL` views across site schemas with explicit `site_code` values.

## Deployment-Time Components

### Hugo Site Repository

The Hugo repository remains the source for public content and search content.

The static host receives the published website.

The ROAD indexer reads Markdown files directly, not built HTML.

### ROAD Hugo Indexer

The indexer:

- parses Hugo Markdown and front matter
- excludes drafts and unpublished pages
- derives canonical URL paths
- computes stable content hashes
- generates SQL upload scripts
- invokes `bin/run-sql.sh`

No SQL*Loader is used.

### SQLcl

SQLcl remains the trusted database deployment/upload mechanism.

Content upload follows the existing ROAD pattern:

```text
trusted script -> generated SQL -> bin/run-sql.sh -> package API -> tables
```

## Core Flows

### Subscribe

```text
Browser
  -> POST /subscribe
  -> ORDS
  -> sub_api.subscribe
  -> subscriber row
  -> email queue row
  -> quick JSON response
```

Confirmation email is not sent synchronously.

### Email Queue

```text
DBMS_SCHEDULER
  -> sub_email.process_queue
  -> SMTP delivery
  -> SENT or FAILED queue row
```

### Analytics

```text
Static page
  -> analytics snippet after load
  -> POST /analytics/pageview
  -> analytics_events insert
  -> 204 No Content
```

Analytics failure must not affect page rendering.

### Search Indexing

```text
Hugo Markdown
  -> ROAD indexer
  -> SQLcl upload
  -> site_search_api
  -> site_pages and site_page_chunks
  -> embeddings and vector index
```

### Search Query

```text
Browser
  -> GET /search?query=...
  -> ORDS
  -> site_search_api.search
  -> query embedding
  -> vector search
  -> page-level JSON results
```

## Architecture Decisions

| Decision | Rationale |
|---|---|
| Public site hosted outside ADB | Keeps site cheap, fast, cacheable, and independent of DB availability |
| One schema per site | Simpler isolation than full multi-tenant filtering |
| SQLcl upload for indexing | Reuses ROAD deployment pattern and avoids SQL*Loader/thick client dependency |
| Public endpoints shallow | Easier static-site integration and front-door routing |
| Admin APIs may be deeper | Admin API structure benefits from resource grouping |
| Search is semantic retrieval only in MVP | Provides value without chatbot/RAG complexity |

## Main Risks

- CORS and front-door routing must be configured correctly.
- Hardcoded site/domain values must be removed before production.
- ADB vector feature support and embedding provider setup must be verified.
- Public search endpoint may need rate controls.
- Email queue failures must be visible and retryable.
