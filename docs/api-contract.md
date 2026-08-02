# ROAD Blogger API Contract

## Purpose

This document defines the concrete HTTP API contract for ROAD Blogger.

The framework-level ORDS standards remain in `spec/ords-api-design-standards-v1.md`. This document narrows those standards for this product and names the actual public and admin endpoints.

## URL Model

ROAD Blogger has two URL surfaces:

1. **Clean public URLs** used by the static site and email links.
2. **Internal ORDS URLs** used behind a front door or for direct ORDS deployments.

Preferred clean public URLs:

```text
POST /subscribe
GET  /confirm?token=...
GET  /unsubscribe?token=...
POST /analytics/pageview
GET  /search?query=...
```

Preferred internal ORDS URLs:

```text
POST /ords/<site-alias>/subscribe
GET  /ords/<site-alias>/confirm?token=...
GET  /ords/<site-alias>/unsubscribe?token=...
POST /ords/<site-alias>/analytics/pageview
GET  /ords/<site-alias>/search?query=...
```

Protected admin/status APIs may use a deeper structure:

```text
/ords/<site-alias>/api/...
```

The subscriber module uses the shallow internal ORDS paths above. Older `/subscriber/...` paths are not part of the MVP contract.

## General Rules

- Request and response JSON fields use `snake_case`.
- Public endpoints must be callable from externally hosted static sites.
- Public endpoints must support same-origin front-door routing and direct cross-origin ORDS calls.
- Public write endpoints should not expose internal errors.
- Public analytics must return `204 No Content`.
- Public subscribe should return a small JSON success object.
- Search returns page-level results, not raw chunks.
- Admin endpoints require authentication.

## CORS

CORS is configured per site.

Allowed origins should include only the real static site origins, for example:

```text
https://simongriffiths.io
https://<github-user>.github.io
```

For simple public calls, prefer request shapes that avoid browser preflight where this does not harm clarity or correctness.

Analytics and subscribe deliberately send JSON as `text/plain` in browser integrations to avoid preflight in locked-down ORDS environments. The subscribe endpoint also accepts `application/json` for non-browser clients.

## Cache Rules

Dynamic endpoints must bypass front-door cache:

```text
/subscribe
/confirm
/unsubscribe
/analytics/pageview
/search
/api/*
```

Static website pages and assets should keep their normal cache policy.

## Error Shape

Where an endpoint returns JSON errors, use:

```json
{
  "error": "VALIDATION_ERROR",
  "message": "A display-safe message.",
  "ora_code": null
}
```

Public anti-abuse paths may intentionally return `200 ok` without revealing whether an action was accepted.

## Public Endpoints

### POST /subscribe

Creates or refreshes a pending subscription request and queues the confirmation email.

Internal ORDS:

```text
POST /ords/<site-alias>/subscribe
```

Authentication:

```text
Public
```

Request headers:

```text
Content-Type: text/plain
Origin: <site origin>
```

The body is JSON even when the browser sends `Content-Type: text/plain`.

Request body:

```json
{
  "email": "reader@example.com",
  "first_name": "Reader",
  "source_url": "https://example.com/posts/example/",
  "website": ""
}
```

Fields:

| Field | Required | Notes |
|---|---:|---|
| `email` | Yes | Email address, max 320 chars |
| `first_name` | No | Optional display name |
| `source_url` | No | Public page where form was submitted |
| `website` | No | Honeypot; real users should leave empty |

Success response:

```text
HTTP 200
Content-Type: application/json
```

```json
{
  "status": "ok",
  "message": "Check your inbox to confirm your subscription."
}
```

Behaviour:

- Must not send SMTP synchronously.
- Must enqueue confirmation email.
- Honeypot or suppression-list hits may return the same success response.
- Missing SMTP configuration must not slow or fail the subscribe request.

### GET /confirm

Confirms a pending subscription token.

Internal ORDS:

```text
GET /ords/<site-alias>/confirm?token=<token>
```

Authentication:

```text
Public
```

Query parameters:

| Parameter | Required | Notes |
|---|---:|---|
| `token` | Yes | Single-use confirmation token |

Preferred response:

```text
HTTP 303 See Other
Location: /subscribe/confirmed?result=<result>
```

Result values:

| Result | Meaning |
|---|---|
| `confirmed` | Subscription activated |
| `already_confirmed` | Token or subscription already confirmed |
| `invalid` | Token missing, invalid, expired, or already consumed |

If the endpoint is used directly without redirects, it may return JSON:

```json
{
  "status": "confirmed"
}
```

Redirect mode is preferred for email links.

### GET /unsubscribe

Unsubscribes a subscriber token.

Internal ORDS:

```text
GET /ords/<site-alias>/unsubscribe?token=<token>
```

Authentication:

```text
Public
```

Query parameters:

| Parameter | Required | Notes |
|---|---:|---|
| `token` | Yes | Subscriber or per-send unsubscribe token |

Preferred response:

```text
HTTP 303 See Other
Location: /subscribe/unsubscribed?result=<result>
```

Result values:

| Result | Meaning |
|---|---|
| `unsubscribed` | Subscriber unsubscribed |
| `already_unsubscribed` | Subscriber was already unsubscribed |
| `invalid` | Token missing or invalid |

The operation must be idempotent.

### POST /analytics/pageview

Records a best-effort public pageview event.

Internal ORDS:

```text
POST /ords/<site-alias>/analytics/pageview
```

Authentication:

```text
Public
```

Request headers:

```text
Content-Type: text/plain
Origin: <site origin>
Host: <request host>
X-Forwarded-Host: <public host, when supplied by a front door>
```

Request body is JSON text:

```json
{
  "path": "/posts/example/",
  "title": "Example post",
  "referrer": "https://example.com/",
  "language": "en-GB",
  "screen_width": 1440,
  "screen_height": 900,
  "timezone": "Europe/London",
  "event_ts": "2026-06-01T09:00:00.000Z",
  "session_id": "anonymous-random-session-id",
  "session_started_at": "2026-06-01T09:00:00.000Z",
  "session_page_seq": 1
}
```

Success response:

```text
HTTP 204 No Content
```

Behaviour:

- Must never block page rendering.
- Insert failures may be swallowed.
- No cookies, `localStorage`, login identity, or subscriber linkage.
- `sessionStorage` may be used for an anonymous session ID, session start timestamp, and page sequence.
- Request metadata may capture user agent, request IP, origin, host, forwarded host, and Cloudflare headers.
- The request body must not contain a trusted site or tenant identifier.
- When several owned domains send pageviews to the same schema, reporting should separate them by captured `Origin`, `Host`, or `X-Forwarded-Host`.

### GET /search

Returns semantic page search results for indexed Hugo content.

Internal ORDS:

```text
GET /ords/<site-alias>/search?query=<query>&limit=10
```

Authentication:

```text
Public
```

Query parameters:

| Parameter | Required | Default | Notes |
|---|---:|---:|---|
| `query` | Yes | | Search query. Do not use `q`; ORDS reserves it for framework query filtering on ADB. |
| `limit` | No | `10` | Suggested max `20` |
| `language` | No | | Optional Hugo language code such as `ro` or `en`; when supplied, results are filtered to indexed pages with that language. |

Success response:

```text
HTTP 200
Content-Type: application/json
```

```json
{
  "items": [
    {
      "title": "Example post",
      "url": "/posts/example/",
      "snippet": "Relevant excerpt from the page...",
      "score": 0.82
    }
  ],
  "count": 1
}
```

Behaviour:

- Returns page-level results.
- Does not return raw chunk IDs.
- Does not generate answers.
- Empty or too-short queries return `400`.
- The endpoint should have basic abuse protection before public production use.

Static-site usage:

- The Hugo search partial renders the form and result container.
- `integrations/hugo/static/js/search.js` calls this endpoint with `query`, `limit`, and the current Hugo language when available.
- Returned `url` values are site-relative links. Browser snippets must reject unsafe URL schemes and protocol-relative URLs before rendering result links.

## Newsletter Tracking Endpoints

Newsletter tracking is part of the broader module and may remain after the MVP pivot.

Preferred clean public URLs:

```text
GET /track/open?t=<open_token>
GET /track/click?s=<send_id>&l=<link_token>&r=<recipient_token>
```

These are deferred for API finalisation unless newsletter sending is included in the first public release.

## Protected Admin/Status Endpoints

Admin endpoints are protected. Exact authentication remains a design decision.

Current internal ORDS base for reporting:

```text
/ords/<site-alias>/admin/reports/...
```

Initial read-only/reporting endpoints:

```text
GET /admin/status
GET /admin/reports/analytics/daily
GET /admin/reports/analytics/top-pages
GET /admin/reports/analytics/source-pages
GET /admin/reports/analytics/sessions
GET /admin/reports/analytics/referrers
GET /admin/reports/analytics/countries
GET /admin/reports/email-queue/summary
GET /admin/reports/search/status
GET /admin/reports/subscribers/summary
GET /admin/reports/subscribers/growth
```

### GET /admin/status

Returns one JSON health snapshot for the site schema:

```json
{
  "generated_at_utc": "2026-06-01T09:00:00Z",
  "invalid_objects": { "count": 0 },
  "config": { "count": 16 },
  "subscribers": {
    "total": 10,
    "active": 8,
    "pending": 1,
    "unsubscribed": 1,
    "suppressed": 0
  },
  "email_queue": {
    "pending": 0,
    "in_progress": 0,
    "sent": 10,
    "failed": 0
  },
  "analytics": { "events": 120 },
  "search": {
    "pages": 40,
    "stale_pages": 0,
    "chunks": 180,
    "embedded_chunks": 180,
    "latest_import_status": "COMPLETE",
    "latest_import_started_at_utc": "2026-06-01T08:44:00Z",
    "latest_import_completed_at_utc": "2026-06-01T08:45:00Z"
  }
}
```

### GET /admin/reports/email-queue/summary

Returns `V_EMAIL_QUEUE_SUMMARY` as an ORDS collection feed.

### GET /admin/reports/search/status

Returns `V_SEARCH_INDEX_STATUS` as an ORDS collection feed.

### GET /admin/reports/subscribers/summary

Returns subscriber counts grouped by subscriber status. The endpoint does not return email addresses or subscriber-level records.

### GET /admin/reports/analytics/daily

Returns daily analytics rows as an ORDS collection feed.

Optional query parameters:

| Parameter | Notes |
|---|---|
| `days` | Positive integer day count. |
| `source_context` | Filters to one captured source context. |

### GET /admin/reports/analytics/top-pages

Returns top page analytics as an ORDS collection feed.

Optional query parameters:

| Parameter | Notes |
|---|---|
| `days` | Positive integer day count. |
| `source_context` | Filters to one captured source context. |
| `limit` | Positive integer row limit. |

### GET /admin/reports/analytics/source-pages

Returns source-aware top page analytics as an ORDS collection feed. This is the preferred page rollup when multiple owned domains or test/live hostnames send analytics into one schema.

Optional query parameters:

| Parameter | Notes |
|---|---|
| `days` | Positive integer day count. |
| `source_context` | Filters to one captured source context. |
| `limit` | Positive integer row limit. |

### GET /admin/reports/analytics/sessions

Returns `V_ANALYTICS_SESSIONS` as an ORDS collection feed. It reports anonymous browser sessions with pageview counts, distinct page counts, max page sequence, and first/last event timestamps.

Optional query parameters:

| Parameter | Notes |
|---|---|
| `days` | Positive integer day count. |
| `source_context` | Filters to one captured source context. |
| `limit` | Positive integer row limit. |

### GET /admin/reports/analytics/referrers

Returns referrer analytics as an ORDS collection feed.

Optional query parameters:

| Parameter | Notes |
|---|---|
| `days` | Positive integer day count. |
| `source_context` | Filters to one captured source context. |
| `limit` | Positive integer row limit. |

### GET /admin/reports/analytics/countries

Returns country analytics as an ORDS collection feed.

Optional query parameters:

| Parameter | Notes |
|---|---|
| `days` | Positive integer day count. |
| `source_context` | Filters to one captured source context. |
| `limit` | Positive integer row limit. |

### GET /admin/reports/subscribers/growth

Returns `V_SUBSCRIBER_GROWTH` as an ORDS collection feed.

### Deferred: GET /api/search/status

Response:

```json
{
  "pages": 120,
  "chunks": 640,
  "embedded_chunks": 640,
  "stale_pages": 0,
  "last_import_status": "COMPLETE",
  "last_import_started_at": "2026-06-01T08:44:00Z",
  "last_import_completed_at": "2026-06-01T08:45:00Z"
}
```

## Content Indexing API

Content indexing is not a public HTTP API in the MVP.

The supported ingestion contract is:

```text
Hugo Markdown indexer
  -> generated SQL
  -> bin/run-sql.sh
  -> site_search_api package
```

The package API should define the stable upload contract for:

- starting an import run
- upserting a page
- marking missing pages stale/deleted
- completing or failing an import run

If a protected ORDS bulk-import endpoint is added later, it must be documented as a separate admin/deployment API.

## Open Decisions

- Whether `GET /search` should return `400` or an empty result for too-short queries.
- Final admin authentication model.
- Whether newsletter tracking endpoints are in the first public release.
- Exact legacy-to-shallow endpoint migration timing.
