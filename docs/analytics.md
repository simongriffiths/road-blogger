# Blog Analytics

The public site remains static-cacheable. Pages include `/js/analytics.js`, which sends a best-effort pageview after `load` using `navigator.sendBeacon()` with a `fetch(..., { keepalive: true })` fallback. The payload is JSON sent as `text/plain`, which keeps cross-origin calls simple and avoids a browser preflight request.

The endpoint is:

```text
POST /ords/blog/analytics/pageview
```

It returns `204 No Content`. Insert failures are intentionally swallowed so page rendering and navigation are never coupled to analytics availability.

When an `Origin` header is supplied, the handler only accepts the configured site origin. The current placeholder is `https://yourdomain.com`; replace it with the real public origin before production.

## Privacy

- No cookies.
- No login dependency.
- No subscriber or admin identity linkage.
- No browser storage.
- IP and Cloudflare request headers are stored only as request metadata for coarse operational analytics.

## Cloudflare Cache Rule

Public `GET` pages can remain cacheable. Add a Cloudflare cache rule that bypasses cache for:

```text
*/ords/blog/analytics/*
```

Keep the rule narrow: only analytics endpoint traffic needs to bypass cache. Static pages and static assets should keep their normal cache policy.

## Useful Queries

```sql
select * from v_analytics_daily_views order by view_date_utc desc;
select * from v_analytics_top_pages order by view_count desc fetch first 20 rows only;
select * from v_analytics_referrers order by view_count desc fetch first 20 rows only;
select * from v_analytics_countries order by view_count desc;
```
