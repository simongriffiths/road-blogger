# Site Statistics Viewer

Status: Draft
Date: 2026-06-11

## Purpose

Provide a simple way for the site owner to view ROAD Blogger site statistics after migration, without opening SQL Developer, SQLcl, or raw ORDS report URLs.

This is a viewing surface over the existing first-party analytics data. It is not a new analytics tracker.

## Current Context

ROAD Blogger already has:

- a public no-cookie pageview collector at `POST /analytics/pageview`
- an append-only `ANALYTICS_EVENTS` table
- aggregate analytics views for daily views, top pages, source pages, sessions, referrers, and countries
- protected admin report endpoints under `/admin/reports/analytics/...`
- a React admin SPA scaffold in `blog_admin/`

Database history reviewed before this spec:

- latest analytics contract run reviewed: `20260608_181949_analytics_module_69226`, success
- latest admin status contract run reviewed: `20260601_183021_admin_status_module_60383`, success
- earlier admin status failures were `ORA-04063` and `ORA-06508` package invalidation failures and were followed by successful runs

## Goals

- Show whether the site is receiving traffic.
- Show which pages are being read.
- Show where traffic appears to come from.
- Show session-level engagement using the anonymous session data already captured.
- Keep the first version small enough to ship quickly.
- Preserve the existing privacy model: no cookies, no long-term visitor identifier, no subscriber or login linkage.
- Reuse protected admin APIs rather than exposing statistics publicly.

## Non-Goals

- No visitor identity, user profiles, or cross-device tracking.
- No cookie banner work.
- No third-party analytics integration.
- No full BI tool, custom SQL builder, export workflow, or campaign attribution engine.
- No automatic alerting in the first version.
- No cross-schema reporting in the first version.
- No email open/click statistics in this viewer unless explicitly added later.

## Primary User

The site owner wants to answer:

- Did traffic arrive today?
- Is traffic rising or falling over the last few days?
- Which pages are getting read?
- Which referrers and countries are visible?
- Are readers opening more than one page per browser session?
- If several owned domains feed this schema, which source context produced the traffic?

## Recommended First Cut

Add a `Stats` section to the existing `blog_admin` React app.

The first screen should include:

- KPI row:
  - views today
  - views yesterday
  - views in the last 7 days
  - views in the last 30 days
  - all-time views
  - sessions shown in the current session report
  - average pages per reported session
- daily pageviews chart for the latest 30 days available from the daily report
- top pages table
- referrers table
- countries table
- recent sessions table, kept compact
- refresh button
- last refreshed timestamp

The UI should be functional and dense, not a marketing dashboard. Tables matter more than decorative cards.

## Existing Data Sources

Use the existing protected ORDS endpoints first:

```text
GET /admin/reports/analytics/daily
GET /admin/reports/analytics/top-pages
GET /admin/reports/analytics/source-pages
GET /admin/reports/analytics/sessions
GET /admin/reports/analytics/referrers
GET /admin/reports/analytics/countries
```

These endpoints return ORDS collection JSON. The frontend should normalize the `items` array through a typed API module, not call `fetch` directly from components.

Expected fields:

```text
daily:
  view_date_utc
  view_count

top-pages:
  page_path
  latest_title
  view_count
  last_view_ts_utc

source-pages:
  source_context
  page_path
  latest_title
  view_count
  last_view_ts_utc

sessions:
  source_context
  session_id
  session_started_at
  pageview_count
  distinct_page_count
  max_session_page_seq
  first_event_ts_utc
  last_event_ts_utc

referrers:
  referrer
  view_count
  last_view_ts_utc

countries:
  country_code
  view_count
  last_view_ts_utc
```

## Date Range Behaviour

The first implementation supports date ranges directly on the protected analytics report endpoints.

Supported query parameters:

- `days`: positive integer day count, capped server-side
- `source_context`: optional source context value as captured from `Origin`, `X-Forwarded-Host`, or `Host`
- `limit`: optional row limit, capped server-side

Implemented shape:

```text
GET /admin/reports/analytics/daily?days=30&source_context=...
GET /admin/reports/analytics/top-pages?days=30&source_context=...&limit=25
GET /admin/reports/analytics/source-pages?days=30&limit=25
GET /admin/reports/analytics/referrers?days=30&source_context=...&limit=25
GET /admin/reports/analytics/countries?days=30&source_context=...&limit=25
GET /admin/reports/analytics/sessions?days=30&source_context=...&limit=50
```

`source-pages` is intentionally fetched without a source filter by the admin UI so the source selector can discover every available source in the selected range.

If these endpoint changes require SQL or ORDS module changes, every SQL script must include an `INTENT` block and must be executed through `bin/run-sql.sh`.

## Source Context

`V_ANALYTICS_SOURCE_PAGES` and `V_ANALYTICS_SESSIONS` expose `source_context`, derived from captured request metadata rather than a browser-supplied site identifier.

Implemented:

- show `source_context` where available
- prefer `source-pages` over global top pages when all sources are selected and multiple source contexts are present
- add a source-context select when one or more source contexts are returned
- default to all sources

## UI States

The stats screen must handle:

- loading
- successful data load
- no analytics events yet
- partial endpoint failure
- authentication failure
- network failure

The empty state should say that no pageview events are available yet and should not imply that tracking is broken.

For authentication failures, the app can show a concise message that the admin session is required. A full auth flow is outside this spec unless the admin app already has one by implementation time.

## Frontend Structure

Use the existing React admin app and keep the data boundary clean:

```text
blog_admin/src/api/analytics.ts
blog_admin/src/types/analytics.ts
blog_admin/src/pages/StatsPage.tsx
blog_admin/src/components/stats/...
```

The existing API client remains the only place that calls `fetch`.

No charting dependency is required for the first cut. A simple SVG or CSS bar chart is enough for daily pageviews.

## Privacy And Security

- Statistics endpoints remain under the protected `/admin/` surface.
- No public statistics endpoint is introduced.
- No analytics payload changes are required.
- No cookies or `localStorage` are introduced for analytics.
- The viewer must not display raw IP addresses.
- Session IDs may be displayed only as truncated operational identifiers if needed for debugging. The first cut should avoid showing full session IDs.

## Acceptance Criteria

- A site owner can open the admin UI and see pageview statistics without writing SQL.
- Daily totals render for the latest available dates.
- Top pages, referrers, countries, and recent sessions render from protected admin report endpoints.
- The UI shows a useful empty state when no analytics rows exist.
- The UI handles endpoint failures without a blank screen.
- The UI works at mobile and desktop widths.
- Protected admin report endpoints are not exposed publicly.
- Existing analytics collection behaviour is unchanged.

## Verification

Frontend verification:

```bash
cd blog_admin
npm run build
```

Endpoint verification:

```bash
bash test/endpoint/admin.endpoint.sh
```

If admin analytics endpoint contracts are changed, add or update SQL contract tests and execute them only through:

```bash
bin/run-sql.sh --env dev --script <script.sql>
```

## Open Questions

- Should the first UI label be `Stats` or `Analytics`? Recommendation: `Stats`.
- Is all-time top-page reporting acceptable for the first cut? Recommendation: yes, ship this first and add date-aware endpoints if it feels wrong in use.
- Should source-context filtering be required immediately for `simongriffiths.io`, `test.simongriffiths.io`, and `elvirasjournal.io`? Resolved: source filtering is implemented in the first stats viewer.
- Should the first version include CSV export? Recommendation: no.
- Should email open/click analytics appear beside page analytics? Recommendation: no, keep email reporting separate.
