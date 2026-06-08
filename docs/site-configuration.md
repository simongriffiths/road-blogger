# Site Configuration

## Purpose

ROAD Blogger needs explicit per-site configuration because the public site is hosted outside ADB and each site schema may serve a different domain.

The first implementation uses a simple `APP_CONFIG` table and `APP_CONFIG_API` helper package.

## Goals

- Remove hardcoded domains, endpoints, and email addresses from package constants.
- Support one schema per website.
- Support both same-origin front-door routing and direct cross-origin ORDS calls.
- Keep configuration simple enough to install manually during early development.

## Proposed Table

```text
APP_CONFIG
  config_key      varchar2 primary key
  config_value    clob
  updated_at      timestamp with time zone
```

Values are strings unless documented otherwise. JSON values can be stored where useful, such as origin allowlists.

## Required Settings

| Key | Example | Purpose |
|---|---|---|
| `SITE_CODE` | `simon` | Stable short identifier |
| `SITE_NAME` | `Simon Griffiths` | Display/admin name |
| `PUBLIC_BASE_URL` | `https://simongriffiths.io` | Canonical public site |
| `ORDS_PUBLIC_BASE_URL` | `https://...oraclecloudapps.com` | Public ORDS host when it differs from the static site |
| `ORDS_SITE_ALIAS` | `simon` | Internal ORDS alias/base path |
| `ALLOWED_ORIGINS` | `["https://simongriffiths.io"]` | CORS allowlist |
| `SUBSCRIBE_ENDPOINT` | `/subscribe` | Public endpoint used by snippets |
| `CONFIRM_ENDPOINT` | `/confirm` | Public confirmation endpoint |
| `UNSUBSCRIBE_ENDPOINT` | `/unsubscribe` | Public unsubscribe endpoint |
| `ANALYTICS_ENDPOINT` | `/analytics/pageview` | Public analytics endpoint |
| `SEARCH_ENDPOINT` | `/search` | Public search endpoint |
| `ADMIN_BASE_URL` | `https://admin.simongriffiths.io` | Admin UI URL |
| `EMAIL_FROM` | `newsletter@simongriffiths.io` | Approved sender |
| `EMAIL_REPLY_TO` | `simon@example.com` | Reply-to address |
| `EMAIL_FROM_NAME` | `Simon Griffiths` | Display sender |
| `EMBEDDING_PROVIDER` | `database` | Embedding provider |
| `EMBEDDING_MODEL` | `ALL_MINILM_L12_V2` | In-database ONNX model name |
| `EMBEDDING_DIMENSIONS` | `384` | Embedding vector dimensions |
| `EMBEDDING_DISTANCE` | `COSINE` | Vector distance metric |
| `EMBEDDING_CREDENTIAL` | | External provider credential name, unused for database provider |
| `SEARCH_MAX_RESULTS` | `20` | Public search limit cap |
| `ANALYTICS_ENABLED` | `Y` | Analytics kill switch |
| `SEARCH_ENABLED` | `Y` | Search kill switch |

## Helper Package

Helper package:

```text
APP_CONFIG_API
```

Suggested functions:

```sql
function get_value(p_key in varchar2) return varchar2;
function get_clob(p_key in varchar2) return clob;
function get_required_value(p_key in varchar2) return varchar2;
function is_origin_allowed(p_origin in varchar2) return boolean;
```

`get_required_value` should raise a clear application error when required configuration is missing.

## Installation

Early development can use a SQL seed script:

```text
db/config/app_config.seed.dev.sql
```

Later, site config can be supplied from environment-specific files or generated SQL scripts.

## Secrets

Do not store raw secrets in `APP_CONFIG`.

Credential material should use the database-supported credential mechanism or install-time protected setup. `APP_CONFIG` may store a credential name, not the secret value.

## CORS Handling

`ALLOWED_ORIGINS` should be authoritative for public browser calls.

Rules:

- exact origin match
- no wildcard in production
- no trailing slash normalization ambiguity
- development origins explicitly listed

Example:

```json
[
  "https://simongriffiths.io",
  "https://test.simongriffiths.io",
  "https://elvirasjournal.io"
]
```

For analytics, multiple owned domains can share the same schema if they are all explicitly allowed. The analytics endpoint records `Origin`, `Host`, and `X-Forwarded-Host` so reports can separate live, test, and other owned domains without a browser-supplied site identifier.

## Open Questions

- Whether config should support typed values or remain simple string/CLOB.
- Whether config seed files should be generated from `road.config`.
- Whether `road.config` remains local tooling only or becomes the canonical source for some values.
