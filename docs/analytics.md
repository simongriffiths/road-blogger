# Blog Analytics

ROAD Blogger analytics is a best-effort pageview collector for externally hosted static sites.

The public site remains static-hosted and cacheable. Pages include a tiny JavaScript snippet that sends a pageview after `load`. The snippet uses `navigator.sendBeacon()` first and falls back to `fetch(..., { keepalive: true })`.

## Endpoint

Preferred public endpoint:

```text
POST /analytics/pageview
```

Preferred internal ORDS endpoint:

```text
POST /ords/<site-alias>/analytics/pageview
```

The endpoint returns:

```text
204 No Content
```

Insert failures must not affect page rendering or navigation.

## Payload

The implementation sends JSON as `text/plain`. This is intentional because it avoids browser CORS preflight for simple cross-origin analytics posts.

Typical fields:

- path
- title
- referrer
- language
- screen width and height
- timezone
- client event timestamp
- anonymous session ID
- session start timestamp
- page sequence within the session

Request metadata is captured server-side where available:

- user agent
- request IP
- request host
- Cloudflare connecting IP
- Cloudflare country
- Cloudflare ray id
- forwarded IP and host headers
- origin

The browser payload does not carry a trusted site identifier. Multiple owned domains are separated by server-captured request context: `Origin`, `Host`, and `X-Forwarded-Host`.

## Sessions

The analytics snippet uses `sessionStorage` to keep one anonymous session ID across normal static page loads on the same origin. It also stores a client-side session start timestamp and increments a page sequence counter for each pageview.

This supports reports such as pages per session without cookies or long-term visitor tracking. The session identifier is random, anonymous, and scoped to the browser session for the current origin.

## CORS

CORS is now a first-class configuration requirement because the public site is hosted outside ADB.

Two deployment modes must be supported:

```text
Same-origin front-door routing
  example.com/analytics/pageview -> ORDS
  Browser sees same origin.

Direct cross-origin ORDS calls
  github-pages-host -> adb-host/ords/<site>/analytics/pageview
  Browser requires CORS.
```

Allowed origins are configured per site in `APP_CONFIG.ALLOWED_ORIGINS`. The module uses exact origin matching through `APP_CONFIG_API`.

Multiple managed domains should be listed explicitly, for example:

```json
[
  "https://simongriffiths.io",
  "https://test.simongriffiths.io",
  "https://elvirasjournal.io"
]
```

The endpoint echoes only the matched origin. Wildcards are not used for production.

## Privacy

- No cookies.
- No `localStorage`.
- `sessionStorage` is used only for an anonymous session ID, session start timestamp, and page sequence.
- No login dependency.
- No subscriber or admin identity linkage.
- IP and Cloudflare request headers are stored only as request metadata for coarse operational analytics.

## Cache Rules

If a front door such as Cloudflare is used, bypass cache only for the dynamic endpoint:

```text
/analytics/pageview
```

or the equivalent internal ORDS path:

```text
/ords/<site-alias>/analytics/*
```

Static pages and assets should keep their normal cache policy.

## Reporting Views

These views are available for SQL Developer, SQLcl, Excel, MCP, or a future UI:

```sql
select * from v_analytics_daily_views order by view_date_utc desc;
select * from v_analytics_top_pages order by view_count desc fetch first 20 rows only;
select * from v_analytics_source_pages order by view_count desc fetch first 20 rows only;
select * from v_analytics_sessions order by last_event_ts desc fetch first 20 rows only;
select * from v_analytics_referrers order by view_count desc fetch first 20 rows only;
select * from v_analytics_countries order by view_count desc;
```

`V_ANALYTICS_TOP_PAGES` is the global page rollup. `V_ANALYTICS_SOURCE_PAGES` groups page views by captured source context first, which is the preferred view when a schema receives events from several owned domains. `V_ANALYTICS_SESSIONS` groups pageviews by anonymous browser session and exposes pages-per-session metrics.

## Reporting Endpoints

No analytics UI is part of the MVP. Protected ORDS collection endpoints expose the same views:

```text
GET /ords/<site-alias>/admin/reports/analytics/daily
GET /ords/<site-alias>/admin/reports/analytics/top-pages
GET /ords/<site-alias>/admin/reports/analytics/source-pages
GET /ords/<site-alias>/admin/reports/analytics/sessions
GET /ords/<site-alias>/admin/reports/analytics/referrers
GET /ords/<site-alias>/admin/reports/analytics/countries
```

The planned owner-facing viewing surface is defined in [Site Statistics Viewer](site-statistics.md).
