#!/usr/bin/env bash
set -euo pipefail

source bin/assert-http.sh

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -o "${RESPONSE_FILE}" \
  "${ORDS_ROOT_URL}/admin/status")"
BODY="$(cat "${RESPONSE_FILE}")"
rm "${RESPONSE_FILE}"

assert_http "GET /admin/status rejects unauthenticated request" 401 "${STATUS}" "${BODY}"

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -o "${RESPONSE_FILE}" \
  "${ORDS_ROOT_URL}/admin/reports/search/status")"
BODY="$(cat "${RESPONSE_FILE}")"
rm "${RESPONSE_FILE}"

assert_http "GET /admin/reports/search/status rejects unauthenticated request" 401 "${STATUS}" "${BODY}"

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -o "${RESPONSE_FILE}" \
  "${ORDS_ROOT_URL}/admin/reports/subscribers/summary")"
BODY="$(cat "${RESPONSE_FILE}")"
rm "${RESPONSE_FILE}"

assert_http "GET /admin/reports/subscribers/summary rejects unauthenticated request" 401 "${STATUS}" "${BODY}"

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -o "${RESPONSE_FILE}" \
  "${ORDS_ROOT_URL}/admin/reports/analytics/top-pages?days=30&limit=10")"
BODY="$(cat "${RESPONSE_FILE}")"
rm "${RESPONSE_FILE}"

assert_http "GET /admin/reports/analytics/top-pages rejects unauthenticated request" 401 "${STATUS}" "${BODY}"
