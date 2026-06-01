#!/usr/bin/env bash
set -euo pipefail

source bin/assert-http.sh

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -o "${RESPONSE_FILE}" \
  "${ORDS_ROOT_URL}/search?query=search&limit=5")"
BODY="$(cat "${RESPONSE_FILE}")"
rm "${RESPONSE_FILE}"

assert_http "GET /search returns results" 200 "${STATUS}" "${BODY}"
assert_body_contains "Search response includes items" "${BODY}" '"items"'
assert_body_contains "Search response includes result URL" "${BODY}" '"url"'

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -o "${RESPONSE_FILE}" \
  "${ORDS_ROOT_URL}/search?query=x")"
BODY="$(cat "${RESPONSE_FILE}")"
rm "${RESPONSE_FILE}"

assert_http "GET /search rejects short query" 400 "${STATUS}" "${BODY}"
