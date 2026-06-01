#!/usr/bin/env bash
set -euo pipefail

source bin/assert-http.sh

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -H "Content-Type: application/json" \
  -o "${RESPONSE_FILE}" \
  -d '{"email":"not-an-email","first_name":"Test","website":""}' \
  "${ORDS_ROOT_URL}/subscribe")"
BODY="$(cat "${RESPONSE_FILE}")"
rm "${RESPONSE_FILE}"

assert_http "POST /subscribe rejects invalid email" 400 "${STATUS}" "${BODY}"
assert_body_contains "Invalid email response is classified" "${BODY}" "invalid_email"

HEADERS_FILE="$(mktemp)"
BODY_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -D "${HEADERS_FILE}" \
  -o "${BODY_FILE}" \
  "${ORDS_ROOT_URL}/confirm")"
HEADERS="$(cat "${HEADERS_FILE}")"
BODY="$(cat "${BODY_FILE}")"
rm "${HEADERS_FILE}" "${BODY_FILE}"

assert_http "GET /confirm without token redirects" 303 "${STATUS}" "${BODY}"
assert_body_contains "Confirm redirect location is classified" "${HEADERS}" "/subscribe/confirmed?result=invalid"

HEADERS_FILE="$(mktemp)"
BODY_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" \
  -D "${HEADERS_FILE}" \
  -o "${BODY_FILE}" \
  "${ORDS_ROOT_URL}/unsubscribe")"
HEADERS="$(cat "${HEADERS_FILE}")"
BODY="$(cat "${BODY_FILE}")"
rm "${HEADERS_FILE}" "${BODY_FILE}"

assert_http "GET /unsubscribe without token redirects" 303 "${STATUS}" "${BODY}"
assert_body_contains "Unsubscribe redirect location is classified" "${HEADERS}" "/subscribe/unsubscribed?result=invalid"
