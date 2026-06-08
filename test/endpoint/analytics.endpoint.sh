#!/usr/bin/env bash
set -euo pipefail

source bin/assert-http.sh

ALLOWED_ORIGIN="${ROAD_ANALYTICS_ALLOWED_ORIGIN:-${ROAD_ORDS_HOST}}"

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -H "Content-Type: text/plain" \
  -H "Origin: ${ALLOWED_ORIGIN}" \
  -H "X-Forwarded-Host: endpoint.example.com" \
  -o "${RESPONSE_FILE}" \
  -d '{"path":"/endpoint-analytics-test","title":"Endpoint Analytics Test","language":"en-GB","screen_width":1280,"screen_height":720,"timezone":"Europe/London","event_ts":"2026-06-01T00:00:00.000Z","session_id":"endpoint-session-1","session_started_at":"2026-06-01T00:00:00.000Z","session_page_seq":1}' \
  "${ORDS_ROOT_URL}/analytics/pageview")"
BODY="$(cat "${RESPONSE_FILE}")"
rm "${RESPONSE_FILE}"

assert_http "POST /analytics/pageview records pageview" 204 "${STATUS}" "${BODY}"

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -H "Content-Type: text/plain" \
  -H "Origin: https://evil.example" \
  -o "${RESPONSE_FILE}" \
  -d '{"path":"/endpoint-analytics-test-disallowed"}' \
  "${ORDS_ROOT_URL}/analytics/pageview")"
BODY="$(cat "${RESPONSE_FILE}")"
rm "${RESPONSE_FILE}"

assert_http "POST /analytics/pageview rejects disallowed origin" 403 "${STATUS}" "${BODY}"
