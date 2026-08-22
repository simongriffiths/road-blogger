# ROAD Blogger Hardening Checklist

Use this before a real public deployment.

## Schema And Packages

- [ ] Run clean drop/create against a disposable schema.
- [ ] All packages compile without errors.
- [ ] ORDS modules are published.
- [ ] Scheduler jobs are created intentionally and not enabled prematurely.
- [ ] Site configuration values are present and not placeholders.
- [ ] No production domain, email sender, or CORS origin is hardcoded in package constants.

## Static Site Hosting

- [ ] Public website is hosted outside ADB.
- [ ] Static pages, assets, RSS, and sitemap are served by GitHub Pages or chosen static host.
- [ ] Public site does not require database availability to render.
- [x] Subscribe, analytics, and search snippets use configured endpoints.
- [ ] Privacy page is published and linked from subscribe form.

## Front-Door Routing

- [ ] Public clean paths route to ORDS where required:
  - [ ] `/subscribe`
  - [ ] `/unsubscribe`
  - [ ] `/analytics/pageview`
  - [ ] `/search`
  - [ ] `/admin` if used
- [ ] Dynamic endpoint paths bypass cache.
- [ ] Static pages and assets retain intended cache policy.
- [ ] Direct cross-origin ORDS mode is either configured and tested or explicitly not used.

## Subscriber Flow

- [ ] Subscribe endpoint returns expected success response.
- [ ] Honeypot submission returns ok and creates no subscriber.
- [ ] Suppressed email returns ok and creates no active subscriber.
- [ ] Confirmation endpoint accepts a valid token.
- [ ] Confirmation endpoint rejects an invalid or reused token.
- [ ] Unsubscribe endpoint accepts a valid token.
- [ ] Unsubscribe endpoint is idempotent.
- [ ] Subscriber SQL contract tests pass.

## Email Queue

- [x] Subscribe creates a pending email queue row.
- [x] Subscribe does not send SMTP synchronously.
- [x] `JOB_PROCESS_EMAIL_QUEUE` exists.
- [ ] Queue processor marks successful sends as `SENT`.
- [x] Queue processor marks failed sends as `FAILED`.
- [x] Missing SMTP credentials in dev/test produce visible failed rows.
- [ ] Retry limits and next-attempt timestamps behave as expected.
- [ ] Failed rows are visible in admin/status queries.

## OCI Email Delivery

- [ ] Approved sender address configured.
- [ ] SPF record added.
- [ ] DKIM record added.
- [ ] DMARC record added or deliberately deferred.
- [ ] Network ACL grant confirmed.
- [ ] SMTP credential/config path verified.
- [ ] Confirmation email renders acceptably in target mail clients.

## Analytics

- [x] Analytics contract tests pass.
- [x] Endpoint returns `204 No Content`.
- [x] Valid origin is accepted.
- [x] Disallowed origin is rejected.
- [x] Missing/failed analytics endpoint does not affect page load.
- [x] Analytics event row captures expected metadata.
- [x] No cookies or `localStorage` are used.
- [x] `sessionStorage` use is limited to anonymous session-level page counts.

## Search

- [ ] ADB version supports required vector features.
- [ ] Embedding provider/model is configured.
- [ ] Hugo Markdown indexer skips drafts.
- [ ] Indexer uploads through SQLcl, not SQL*Loader.
- [ ] Unchanged pages are not rechunked unnecessarily.
- [ ] Changed pages are rechunked and re-embedded.
- [ ] Deleted/stale pages are marked or removed according to the chosen policy.
- [x] Vector index exists after embedding dimensions are final.
- [ ] Search endpoint returns page-level JSON results.
- [ ] Empty or very short queries are handled safely.
- [ ] Search endpoint has basic abuse/rate controls if exposed publicly.

## Admin/Status

- [x] Admin endpoints require authentication.
- [x] Unauthenticated admin requests return 401 or equivalent.
- [x] Every admin handler requires the specific database permission its operation needs, not just a valid token (`build-plan-01-auth0-adoption.md` phase 9).
- [ ] Status views expose:
  - [ ] subscriber counts
  - [ ] email queue failures
  - [ ] analytics rollups
  - [ ] search index status
- [ ] Admin UI hosting decision is documented.

## GDPR And Privacy

- [ ] Consent records are retained.
- [ ] Erasure flow removes raw personal data.
- [ ] Suppression safety still works after erasure.
- [ ] Analytics privacy statement describes no-cookie/no-login model.
- [ ] Unsubscribe link is present in all outbound emails.

## Verification Queries

```sql
select count(*) from v_active_subscribers;
```

Analytics views are planned under the revised implementation and may not exist until that module is rebuilt.

```sql
select * from v_analytics_daily_views order by view_date_utc desc;
select * from v_analytics_top_pages order by view_count desc fetch first 20 rows only;
select * from v_analytics_referrers order by view_count desc fetch first 20 rows only;
select * from v_analytics_countries order by view_count desc;
```

Planned search/status queries:

```sql
select * from v_search_index_status;
select status, count(*) from email_queue group by status;
```
