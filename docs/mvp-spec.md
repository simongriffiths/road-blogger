# ROAD Blogger MVP Specification

## Architecture

```text
Hugo repository
  -> builds static website
  -> publishes to GitHub Pages or other static host
  -> runs ROAD content indexer against Markdown files

ROAD indexing/deploy tooling
  -> parses Hugo Markdown/front matter
  -> uploads published page records through SQLcl
  -> calls PL/SQL package APIs

Oracle ADB schema
  -> stores app state
  -> runs PL/SQL business logic
  -> runs DBMS_SCHEDULER jobs
  -> stores vectors and search metadata

ORDS
  -> exposes public service endpoints
  -> exposes protected admin/status endpoints
```

## Configuration

The MVP needs a per-site configuration model before production.

Required settings:

| Setting | Purpose |
|---|---|
| `SITE_CODE` | Stable local identifier |
| `SITE_NAME` | Human-readable site name |
| `PUBLIC_BASE_URL` | Canonical public site URL |
| `ORDS_SITE_ALIAS` | Short ORDS schema alias/base path |
| `ALLOWED_ORIGINS` | CORS allowlist |
| `SUBSCRIBE_ENDPOINT` | Public or internal subscribe endpoint |
| `ANALYTICS_ENDPOINT` | Public or internal analytics endpoint |
| `SEARCH_ENDPOINT` | Public or internal search endpoint |
| `EMAIL_FROM` | Approved sender |
| `EMAIL_REPLY_TO` | Reply-to address |
| `ADMIN_BASE_URL` | Admin UI URL |
| `EMBEDDING_PROVIDER` | Provider or in-database model choice |
| `EMBEDDING_MODEL` | Embedding model name |
| `EMBEDDING_DIMENSIONS` | Embedding vector dimensions |
| `EMBEDDING_DISTANCE` | Vector distance metric |

The initial implementation uses a simple `APP_CONFIG` table plus `APP_CONFIG_API` package helpers.

## URL Contract

The concrete API contract is defined in `docs/api-contract.md`.

Public preferred:

```text
POST /subscribe
GET  /unsubscribe
POST /analytics/pageview
GET  /search?query=...
```

Internal ORDS preferred:

```text
POST /ords/<site>/subscribe
GET  /ords/<site>/unsubscribe
POST /ords/<site>/analytics/pageview
GET  /ords/<site>/search?query=...
```

Admin APIs may use a deeper structure where useful:

```text
/ords/<site>/api/subscribers
/ords/<site>/api/email-queue
/ords/<site>/api/analytics/daily
/ords/<site>/api/search/status
```

## Subscribe Flow

```text
Browser
  -> POST /subscribe
  -> ORDS
  -> sub_api.subscribe
  -> validate/honeypot/rate checks
  -> insert or update subscriber
  -> enqueue confirmation email
  -> commit
  -> return ok
```

The public request must not send SMTP synchronously.

## Email Queue Flow

```text
JOB_PROCESS_EMAIL_QUEUE
  -> claim pending rows
  -> send email through sub_email
  -> mark SENT or FAILED
  -> schedule retry where appropriate
```

Queue processing should be observable from admin/status queries.

## Analytics Flow

```text
Static page load
  -> analytics snippet runs after load
  -> sendBeacon text/plain JSON
  -> fetch keepalive fallback
  -> POST /analytics/pageview
  -> insert ANALYTICS_EVENTS
  -> return 204
```

If the endpoint fails, the browser should ignore the failure.

## Search Indexing Flow

```text
Hugo Markdown files
  -> ROAD indexer reads front matter and body
  -> skip draft/unpublished pages
  -> compute content hash
  -> generate SQLcl upload script
  -> site_search_api.upsert_page(...)
  -> package stores page and chunks
  -> changed chunks receive embeddings
```

No SQL*Loader. No thick client dependency.

## Search Query Flow

```text
Browser
  -> static Hugo search partial and JavaScript
  -> GET /search?query=...
  -> ORDS
  -> site_search_api.search
  -> generate query embedding
  -> vector search against SITE_PAGE_CHUNKS
  -> aggregate chunk hits to page results
  -> return JSON
```

Response shape:

```json
{
  "items": [
    {
      "title": "Post title",
      "url": "/posts/example/",
      "snippet": "Relevant excerpt from the page...",
      "score": 0.82
    }
  ]
}
```

## Search MVP Rules

Included:

- Markdown/front matter parsing
- page metadata upload
- body text upload
- chunking
- embeddings
- vector search
- page-level result aggregation
- JSON public endpoint

Excluded:

- generated answers
- conversational memory
- arbitrary file indexing
- website crawling
- cross-site search
- admin editing of indexed content

## Testing

Required contract tests:

- subscribe creates subscriber and email queue row
- subscribe does not call SMTP synchronously
- email queue marks success/failure
- analytics insert accepts valid payload
- analytics rejects disallowed origin
- search upsert creates page/chunk rows
- unchanged content is not reprocessed
- changed content is rechunked/re-embedded
- search returns expected page result for seeded vectors

Required endpoint tests:

- `POST /subscribe`
- `GET /unsubscribe`
- `POST /analytics/pageview`
- `GET /search?query=...`

Hosted endpoint tests require `ROAD_ORDS_HOST`.
