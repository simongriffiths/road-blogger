# ROAD Blogger Data Model

This document describes the target product data model. Some objects already exist; others are planned for the revised MVP.

## Entity Summary

```text
SUBSCRIBERS
  -> SUPPRESSION_LIST
  -> EMAIL_QUEUE
  -> NEWSLETTER_SENDS / SEND_RECIPIENTS
  -> OPEN_EVENTS / CLICK_EVENTS

ANALYTICS_EVENTS

SITE_PAGES
  -> SITE_PAGE_CHUNKS
  -> SITE_SEARCH_IMPORT_RUNS

APP_CONFIG
```

## Site Configuration

### APP_CONFIG

Per-schema site configuration, managed through `APP_CONFIG_API`.

| Column | Purpose |
|---|---|
| config_key | Stable setting name |
| config_value | Setting value |
| updated_at | Last update timestamp |

Required settings include:

- site code
- site name
- public base URL
- ORDS site alias
- allowed CORS origins
- subscribe endpoint
- analytics endpoint
- search endpoint
- email sender
- email reply-to
- admin base URL
- embedding provider/model

## Subscriber Tables

### SUBSCRIBERS

Core subscriber records. One row per email address in the active pipeline.

| Column | Notes |
|---|---|
| subscriber_id | Primary key |
| email | Unique case-insensitive email |
| first_name | Optional |
| status | `PENDING`, `ACTIVE`, `UNSUBSCRIBED`, `BOUNCED` |
| confirm_token | Single-use double opt-in token |
| unsubscribe_token | Stable subscriber unsubscribe token |
| signup_ts | Consent timestamp |
| signup_ip | Consent IP metadata |
| signup_source_url | Page where form was submitted |
| consent_given | Must be `Y` |
| confirm_ts | Confirmation timestamp |
| confirm_ip | Confirmation IP metadata |
| unsubscribed_ts | Unsubscribe timestamp |
| bounce_ts | Bounce timestamp |
| bounce_type | `HARD` or `SOFT` |

### SUPPRESSION_LIST

Permanent record of addresses that must never be mailed.

| Column | Notes |
|---|---|
| suppression_id | Primary key |
| email | Normalised lowercase email, nullable after erasure |
| email_hash | SHA-256 hash retained after erasure |
| reason | `UNSUBSCRIBED`, `HARD_BOUNCE`, `ERASURE_REQUEST`, `ADMIN` |
| subscriber_id | Nullable subscriber reference |
| suppressed_ts | Suppression timestamp |
| notes | Optional admin note |

### RATE_LIMIT_LOG

Subscribe attempt log.

| Column | Notes |
|---|---|
| log_id | Primary key |
| ip_address | IPv4 or IPv6 |
| attempt_ts | Attempt timestamp |

## Email Queue

### EMAIL_QUEUE

Transactional email queue for confirmation emails and similar short messages.

| Column | Notes |
|---|---|
| email_queue_id | Primary key |
| email_type | `CONFIRM_SUBSCRIPTION`, later `UNSUBSCRIBE_ACK` |
| subscriber_id | Subscriber to email |
| status | `PENDING`, `IN_PROGRESS`, `SENT`, `FAILED` |
| attempt_count | Retry count |
| next_attempt_ts | Scheduler eligibility timestamp |
| last_attempt_ts | Most recent attempt |
| sent_ts | Successful send timestamp |
| last_error | Last observed failure |
| created_ts | Queue creation timestamp |
| updated_ts | Last state change timestamp |

Public subscribe requests should enqueue and return quickly. SMTP delivery should happen in `JOB_PROCESS_EMAIL_QUEUE`.

## Newsletter Tables

These remain part of the broader product direction but are not the first implementation focus after the hosting/search pivot.

### NEWSLETTER_SENDS

One row per newsletter send job.

| Column | Notes |
|---|---|
| send_id | Primary key |
| subject | Email subject |
| body_text | Plain text body |
| body_html | Optional HTML body |
| status | `DRAFT`, `QUEUED`, `IN_PROGRESS`, `COMPLETE`, `FAILED`, `CANCELLED` |
| total_recipients | Snapshot at queue time |
| sent_count | Sent count |
| failed_count | Failed count |
| created_ts | Creation timestamp |
| queued_ts | Queue timestamp |
| started_ts | Start timestamp |
| completed_ts | Completion timestamp |

### SEND_RECIPIENTS

Per-subscriber per-send dispatch record.

| Column | Notes |
|---|---|
| recipient_id | Primary key |
| send_id | Newsletter send |
| subscriber_id | Subscriber |
| status | `PENDING`, `SENT`, `FAILED`, `SUPPRESSED` |
| open_token | Per-send open token |
| unsub_token | Per-send unsubscribe token |
| sent_ts | Sent timestamp |
| failed_ts | Failure timestamp |
| failure_reason | Failure detail |

### LINK_REGISTRY

Registry of original URLs rewritten for click tracking.

### OPEN_EVENTS

Pixel load events. Directional metric only.

### CLICK_EVENTS

Tracked link click events.

## Analytics

### ANALYTICS_EVENTS

Append-only public page analytics. Independent of subscribers and newsletter tracking.

| Column | Notes |
|---|---|
| event_id | Primary key |
| event_ts | Server receipt timestamp |
| client_event_ts | Client timestamp as supplied |
| session_id | Anonymous browser session identifier from `sessionStorage` |
| session_started_at | Client-generated session start timestamp |
| session_page_seq | Client-generated pageview sequence within the session |
| page_path | Path and query string |
| page_title | Browser document title |
| referrer | Browser referrer |
| language | Browser language or Accept-Language fallback |
| screen_width | Browser-reported screen width |
| screen_height | Browser-reported screen height |
| timezone | Browser timezone name |
| user_agent | Request user agent |
| request_ip | Best available request IP |
| request_host | HTTP Host header received by ORDS or the front door |
| cf_connecting_ip | Cloudflare connecting IP when available |
| cf_ipcountry | Cloudflare country code when available |
| cf_ray | Cloudflare ray id when available |
| x_forwarded_for | Forwarded chain when available |
| x_forwarded_host | Forwarded public host when supplied by a front door |
| origin | Browser Origin header when supplied |

Key decisions:

- no cookies
- no `localStorage`
- `sessionStorage` is used only for anonymous session-level page counts
- no login dependency
- no subscriber linkage
- best-effort inserts
- source/domain context is captured from request metadata, not from a trusted browser-supplied site identifier

## Search

### SITE_SEARCH_IMPORT_RUNS (planned)

Records Hugo content indexing runs.

| Column | Notes |
|---|---|
| import_run_id | Primary key |
| source_root | Hugo content root or repo path |
| started_at | Start timestamp |
| completed_at | Completion timestamp |
| status | `RUNNING`, `COMPLETE`, `FAILED` |
| pages_seen | Count from source |
| pages_changed | Changed page count |
| pages_deleted | Deleted/stale page count |
| chunks_created | New chunk count |
| error_message | Failure detail |

### SITE_PAGES (planned)

One row per published Hugo page.

| Column | Notes |
|---|---|
| page_id | Primary key |
| url_path | Canonical path, unique |
| canonical_url | Full public URL |
| source_path | Markdown file path |
| title | Page title |
| description | Page description |
| language | Language code |
| published_at | Publish date from front matter |
| updated_at | Last update date from front matter or file metadata |
| tags_json | Tags/categories as JSON |
| body_text | Normalized Markdown/plain text |
| content_hash | Stable hash of indexed content |
| status | `PUBLISHED`, `STALE`, `DELETED` |
| last_indexed_at | Last successful indexing timestamp |

### SITE_PAGE_CHUNKS (planned)

Searchable chunks for semantic search.

| Column | Notes |
|---|---|
| chunk_id | Primary key |
| page_id | Parent page |
| chunk_seq | Chunk order within page |
| heading | Nearest heading/context |
| chunk_text | Searchable chunk text |
| content_hash | Hash of chunk text/context |
| embedding | Native `VECTOR` column |
| created_at | Creation timestamp |
| updated_at | Last update timestamp |

Expected index:

```text
HNSW vector index on `SITE_PAGE_CHUNKS.embedding` using cosine distance:

```text
IDX_SITE_PAGE_CHUNKS_EMBEDDING_HNSW
```
```

Oracle Text indexes may be added later for hybrid search.

## Views

Existing or planned views:

| View | Purpose |
|---|---|
| V_ACTIVE_SUBSCRIBERS | Active subscribers eligible for sends |
| V_SEND_SUMMARY | Per-send analytics rollup |
| V_SUBSCRIBER_GROWTH | Subscriber growth over time |
| V_ANALYTICS_DAILY_VIEWS | Daily pageview counts |
| V_ANALYTICS_TOP_PAGES | Top pages by views |
| V_ANALYTICS_REFERRERS | Referrer rollup |
| V_ANALYTICS_COUNTRIES | Country rollup |
| V_SEARCH_INDEX_STATUS | Search page/chunk/index status |
