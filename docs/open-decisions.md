# Open Decisions

This document tracks unresolved product and architecture decisions.

## API

### Subscribe Content Type

Decision needed:

- `application/json`, which is clearer but requires CORS preflight in direct cross-origin mode
- `text/plain` JSON, which avoids preflight but is less conventional

Current leaning:

- keep analytics as `text/plain`
- use `application/json` for subscribe unless preflight becomes operationally painful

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

Decision:

- use ORDS First Party Auth for protected admin/status APIs in the MVP
- defer JWT or custom admin authentication until the admin surface expands beyond read-only operational status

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
