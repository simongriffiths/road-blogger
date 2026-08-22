# Open Decisions

This document tracks unresolved product and architecture decisions.

## API

### Subscribe Content Type

Decision:

- browser integrations send JSON as `text/plain`
- the endpoint still accepts `application/json` for non-browser clients
- this avoids preflight in locked-down ORDS environments where explicit `OPTIONS` handlers are not available

### Short Search Queries

Decision needed:

- return `400 Bad Request`
- return empty result set

Current leaning:

- return empty result for one-character/blank queries from browser UX
- return `400` only for malformed parameters

### Endpoint Migration

Legacy implementation used paths such as:

```text
/subscriber/subscribe
```

Target public/internal contract uses:

```text
/subscribe
/confirm
/unsubscribe
```

Decision:

- migrate directly before further endpoint work
- do not keep compatibility aliases for the MVP

## Hosting And Routing

### First Front Door

Decision needed:

- Cloudflare
- GitHub Pages routing plus direct ORDS calls
- OCI Load Balancer / vanity URL
- another static host/proxy

Current leaning:

- design to work with front-door routing but keep direct ORDS mode possible

### Analytics Source Context

Decision:

- support multiple owned or managed domains without introducing a multi-tenant product model
- keep the public analytics payload page-focused; browsers do not send a trusted `site_code`, `site_env`, or tenant identifier
- resolve source context from request metadata captured by ORDS: `Origin`, `Host`, and `X-Forwarded-Host`
- keep CORS as an exact allowlist of permitted origins, with multiple managed domains listed explicitly
- use direct cross-origin ORDS calls as the simple path and same-origin Cloudflare/front-door routing as the clean URL path

Rationale:

- `simongriffiths.io`, `test.simongriffiths.io`, and `elvirasjournal.io` can be separated by captured domain context
- the analytics procedure does not need to decide whether a site is production, test, or a separate publication
- the data model remains forward-compatible for owner-level reporting without adding SaaS-style tenant isolation

### Analytics Session Tracking

Decision:

- use `sessionStorage` to create and reuse one anonymous session ID across static page loads on the same origin
- store a client-generated session start timestamp and page sequence counter alongside each pageview
- do not use cookies, `localStorage`, subscriber identity, or a long-term visitor identifier

Rationale:

- static GitHub-hosted pages need browser-side state to avoid creating a new session for every page load
- `sessionStorage` is scoped to the current origin and browser session, which is enough for pages-per-session reporting
- this keeps ROAD Blogger analytics session-level rather than visitor-level

### Admin UI Hosting

Decision needed:

- ORDS `UI_ASSETS`
- static host
- separate admin host

Current leaning:

- admin/status APIs first
- defer full admin UI hosting choice

## Authentication

### Admin Auth

Decision (superseded 2026-08-22, see `planning/build-plan-01-auth0-adoption.md`):

- Auth0 issues the token and establishes identity; ORDS gates by scope (`blog.api`, `road.admin.rw`); the database gates by permission (`road_ctx_pkg.require_permission`), managed at runtime through the admin screens
- this replaced ORDS First Party Auth, which required a database account per admin user
- see `docs/how-authentication-works.md` for the full model

## Search

### Embedding Provider

Decision:

- use in-database Oracle AI Database embeddings for the MVP
- load an ONNX model into the site schema
- do not use OpenAI/Cohere/external embedding APIs for the MVP
- keep client-side/script-generated embeddings only as a future fallback

### Vector Dimensions And Index

Decision:

- model: Oracle prebuilt `all_MiniLM_L12_v2` augmented ONNX, loaded as `ALL_MINILM_L12_V2`
- vector dimension: `384`
- distance metric: cosine
- initial vector index: HNSW unless Free ADB resource constraints force exact search or IVF

Note:

- raw Hugging Face transformer ONNX files are not the MVP loading target
- the database model must be augmented for Oracle AI Database text-to-vector embedding generation
- model bootstrap uses `DBMS_VECTOR.LOAD_ONNX_MODEL_CLOUD`, not the normal app deploy

### Hybrid Search

Decision needed:

- vector-only MVP
- vector plus Oracle Text from day one

Current leaning:

- vector-only MVP, table design compatible with Oracle Text later

## Email

### Queue Retry Policy

Decision needed:

- max retry count
- backoff intervals
- manual retry controls

Current leaning:

- 5 attempts with simple increasing delay

### Scheduler Enablement

Decision needed:

- create scheduler jobs disabled by default
- create enabled after config validation

Current leaning:

- disabled or safe-no-op until required config exists

## Schema Model

### Shared ROAD Core Schema

Decision needed:

- keep all code duplicated per site schema
- introduce shared `ROAD_CORE` package schema later

Current leaning:

- duplicate per site schema for MVP
- consider shared core only after APIs stabilise
