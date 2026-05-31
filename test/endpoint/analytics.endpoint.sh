#!/usr/bin/env bash
set -euo pipefail

source bin/assert-http.sh

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -H "Content-Type: text/plain" \
  -H "Origin: https://yourdomain.com" \
  -o "${RESPONSE_FILE}" \
  -d '{"path":"/test","title":"Test Page","language":"en-GB","screen_width":1280,"screen_height":720,"timezone":"Europe/London","event_ts":"2026-01-01T00:00:00.000Z"}' \
  "${ORDS_ROOT_URL}/analytics/pageview")"
BODY="$(cat "${RESPONSE_FILE}")"
rm "${RESPONSE_FILE}"

assert_http "POST /analytics/pageview records pageview" 204 "${STATUS}" "${BODY}"
