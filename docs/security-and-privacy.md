# Security And Privacy

## Purpose

This document defines the security and privacy expectations for ROAD Blogger.

## Security Model

ROAD Blogger is not a full multi-tenant SaaS product. The preferred deployment model is one schema per site.

Isolation comes from:

- separate schemas
- separate ORDS schema aliases
- per-site configuration
- optional read-only reporting grants

## Public Endpoints

Public endpoints:

- subscribe
- confirm
- unsubscribe
- analytics pageview
- search
- newsletter tracking if enabled

Public endpoints must:

- validate inputs
- avoid exposing internal errors
- apply CORS allowlists where browser calls are cross-origin
- have abuse controls appropriate to their risk
- keep response shapes stable

## Admin Endpoints

Admin endpoints must require authentication.

The admin auth model (settled 2026-08-22, see `docs/how-authentication-works.md`): Auth0 issues
the token; ORDS admits it by scope (`blog.api` on `/admin/*`, `road.admin.rw` on `/access/*`); the
database checks a specific permission per handler (`road_ctx_pkg.require_permission`), managed at
runtime through the admin screens rather than baked into the token.

No admin endpoint should be publicly accessible without authentication, and every admin handler
must call `road_ctx_pkg.begin_request` and hold the specific permission its operation requires —
`bin/check-handler-coverage.sh` verifies the first of those two, not the second.

## CORS

CORS is per-site configuration.

Rules:

- exact origin allowlist
- no production wildcard
- include development origins explicitly
- distinguish same-origin front-door mode from direct cross-origin mode

Analytics and subscribe use `text/plain` JSON from browser integrations to avoid preflight. Subscribe also accepts `application/json` for non-browser clients.

## Cache Safety

Dynamic endpoints must bypass front-door cache:

- `/subscribe`
- `/confirm`
- `/unsubscribe`
- `/analytics/pageview`
- `/search`
- `/api/*`

Static pages/assets should remain cacheable.

## Subscriber Data

Subscriber data is personal data.

Requirements:

- consent timestamp retained
- signup source URL retained
- confirmation timestamp retained
- unsubscribe supported from every email
- suppression safety preserved after erasure
- raw email removed or anonymised during erasure where required

## Analytics Privacy

Analytics must remain privacy-conscious:

- no cookies
- no cookies or `localStorage`
- `sessionStorage` is used only for anonymous session-level page counts
- no login dependency
- no subscriber linkage
- no cross-site identity
- no fingerprinting intent

Stored metadata may include:

- page path
- title
- referrer
- language
- screen size
- timezone
- user agent
- request IP
- Cloudflare request headers

The privacy policy must describe this clearly.

## Search Privacy

Search indexes public site content only.

Do not index:

- drafts
- private notes
- unpublished future content
- secrets
- local config files

Search queries may be logged later for quality/abuse analysis, but this is not required for MVP and should be documented before implementation.

## Secrets

Do not commit secrets.

Do not store raw secrets in `APP_CONFIG`.

Use database-supported credentials or protected install-time setup for:

- SMTP credentials
- embedding provider API keys
- future admin auth secrets

## Abuse Controls

MVP controls:

- subscribe honeypot
- subscribe rate limiting
- origin allowlist
- search query length limits
- search result limit cap

Likely future controls:

- IP-based search rate limiting
- email-domain throttles
- bot challenge at front door
- admin audit log

## Erasure And Suppression

Erasure must not allow a previously suppressed email to be re-added accidentally.

Preferred model:

- remove raw email where legally required
- retain salted or stable hash for suppression checking
- clear subscriber references where appropriate
- keep minimal suppression reason/timestamp

The existing suppression/erasure semantics need review before production.
