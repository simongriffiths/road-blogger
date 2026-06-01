# Deployment

## Purpose

This document defines the target deployment flow for ROAD Blogger after the move to external static-site hosting.

## Deployment Targets

ROAD Blogger has two deployment targets:

1. Static website host.
2. Oracle ADB site schema exposed through ORDS.

These are deployed independently but should be coordinated by the same release process.

## Prerequisites

- ADB instance available.
- Site schema created.
- SQLcl saved connection configured.
- ORDS enabled for the site schema.
- Static host configured.
- Front-door routing configured if clean public URLs are required.
- OCI Email Delivery configured before production email sends.
- In-database ONNX embedding model loaded before search indexing.

## Free ADB Developer Setup

The reference developer target is an Oracle Free ADB where other applications may already exist.

Use the admin scripts carefully:

```bash
sql -name road_blogger_free_admin @db/admin/free-dev-preflight.sql
sql -name road_blogger_free_admin @db/admin/create-road-blogger-free-dev-user.sql
```

The preflight script is read-only. The create script creates only the ROAD Blogger development schema and enables ORDS only for that schema.

After the schema exists, create a separate SQLcl saved connection for normal application deployments:

```text
road_blogger_free_dev
```

Do not use the admin connection for application deploys.

## Database Deployment

Target command pattern:

```bash
bin/run-sql.sh --env dev --script deploy/drop/00_full.sql
bin/run-sql.sh --env dev --script deploy/create/00_full.sql
```

Production should use an upgrade path rather than destructive drop/create.

## Site Configuration Deployment

After database objects exist:

```bash
bin/run-sql.sh --env dev --script db/config/app_config.seed.dev.sql
```

The seed file should set:

- public base URL
- ORDS site alias
- CORS origins
- endpoint paths
- email sender metadata
- search embedding metadata

## Static Site Deployment

The static site is built and published outside ADB.

Example shape:

```bash
hugo --minify
```

Then publish using the host's deployment mechanism, such as GitHub Pages.

ROAD Blogger does not upload the public website files into ADB.

## Search Index Deployment

Before indexing, load the schema-local embedding model if it is not already present.

For the MVP the selected model is:

```text
Oracle prebuilt all_MiniLM_L12_v2 augmented ONNX
schema model: ALL_MINILM_L12_V2
dimension: 384
provider: database
```

Model installation is a bootstrap/setup step, not part of routine app deploy:

The validated loading path is `DBMS_VECTOR.LOAD_ONNX_MODEL_CLOUD` using a direct, non-redirecting Object Storage URL for the augmented ONNX file. The site schema needs `CREATE MINING MODEL`. On the Free ADB dev environment, it also needed `EXECUTE` on the concrete ADB `DBMS_CLOUD` implementation package so `DBMS_VECTOR` could call `DBMS_CLOUD.GET_OBJECT` internally.

Do not load the raw Hugging Face transformer ONNX file directly. The database embedding path needs an augmented model with the tokenisation pipeline and text input/output shape expected by Oracle AI Database.

The installer script should be updated to wrap this cloud-loader path before routine use:

```bash
bin/install-embedding-model.sh --env dev
```

After Hugo content is ready:

```bash
bin/index-hugo-content.sh --env dev --content-root ../site/content
```

Target behaviour:

- parse Markdown/front matter
- skip drafts
- generate SQL upload scripts
- invoke `bin/run-sql.sh`
- call `site_search_api`
- update page/chunk rows
- generate embeddings using the configured in-database model

No SQL*Loader.

## Admin UI Deployment

The admin UI hosting decision is separate from public site hosting.

Options:

- ORDS-backed `UI_ASSETS`
- same static host as the public site
- separate admin static host

For MVP, admin can start as protected status APIs before expanding the React UI.

## Front-Door Routing

Preferred public routes:

```text
/subscribe
/confirm
/unsubscribe
/analytics/pageview
/search
/admin
```

These should route to internal ORDS paths:

```text
/ords/<site>/subscribe
/ords/<site>/confirm
/ords/<site>/unsubscribe
/ords/<site>/analytics/pageview
/ords/<site>/search
/ords/<site>/api/...
```

Dynamic routes must bypass cache.

## Verification

Run SQL contract tests:

```bash
bin/run-sql.sh --env dev --script test/contract/subscriber_module.sql
```

Planned:

```bash
bin/run-sql.sh --env dev --script test/contract/analytics_module.sql
bin/run-sql.sh --env dev --script test/contract/search_module.sql
```

Run endpoint tests after setting `ROAD_ORDS_HOST`:

```bash
bin/run-endpoint-tests.sh --env dev
```

## Release Checklist

- [ ] Database deploy/upgrade complete.
- [ ] Site config seeded.
- [ ] ORDS endpoints published.
- [ ] Static site deployed.
- [ ] Front-door routes active.
- [ ] Dynamic paths bypass cache.
- [ ] SQL contract tests pass.
- [ ] Hosted endpoint tests pass.
- [ ] Search index run complete.
- [ ] Email queue job checked.
- [ ] SMTP sender verified.
