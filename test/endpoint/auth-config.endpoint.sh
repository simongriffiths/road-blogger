#!/usr/bin/env bash
set -euo pipefail

# Verifies the authentication CONFIGURATION before anything that depends on a working token.
#
# ORDS fetches Auth0's key document over the network to obtain the public key that verifies token
# signatures. If the configured address does not serve this tenant's keys, every protected endpoint
# returns a generic 401 indistinguishable from a bad token. road-cal ran red for days on exactly
# that, because the only signal was a 401 ten steps removed from the cause.
#
# CONFIGURED_JWK_URL is read from the database by bin/run-endpoint-tests.sh -- it is the value ORDS
# will actually use. Do NOT rebuild it from ROAD_AUTH0_DOMAIN here: that reconstructs the
# conventional address and compares it to itself, which passes against a live misconfiguration.

source bin/assert-http.sh

if [[ -z "${CONFIGURED_JWK_URL:-}" ]]; then
  echo "[FAIL] CONFIGURED_JWK_URL is not set - run through bin/run-endpoint-tests.sh" >&2
  exit 1
fi

echo "[TEST] Configured key address belongs to the Auth0 tenant under test"
case "${CONFIGURED_JWK_URL}" in
  "https://${ROAD_AUTH0_DOMAIN}/"*)
    echo "[PASS] key address is on ${ROAD_AUTH0_DOMAIN}"
    ;;
  *)
    echo "[FAIL] The database is configured to fetch keys from a different host" >&2
    echo "[FAIL]   configured: ${CONFIGURED_JWK_URL}" >&2
    echo "[FAIL]   expected on: ${ROAD_AUTH0_DOMAIN}" >&2
    echo "[FAIL] Re-run bin/render-auth-config.sh and redeploy 80_standalone.generated.sql" >&2
    exit 1
    ;;
esac

RESPONSE_FILE="$(mktemp)"
STATUS="$(curl -s -w "%{http_code}" -o "${RESPONSE_FILE}" "${CONFIGURED_JWK_URL}")"
BODY="$(cat "${RESPONSE_FILE}")"
rm -f "${RESPONSE_FILE}"

assert_http "Key document is reachable" 200 "${STATUS}" "${BODY}"
assert_body_contains "Key document contains a signing key" "${BODY}" '"kty"'
assert_body_contains "Key document offers RS256" "${BODY}" 'RS256'

echo "[TEST] Configured issuer matches the tenant"
case "${CONFIGURED_ISSUER}" in
  "https://${ROAD_AUTH0_DOMAIN}/")
    echo "[PASS] issuer is https://${ROAD_AUTH0_DOMAIN}/ (with the trailing slash)"
    ;;
  *)
    echo "[FAIL] issuer is ${CONFIGURED_ISSUER}" >&2
    echo "[FAIL] Auth0 puts a TRAILING SLASH on the issuer; ORDS compares it as text" >&2
    exit 1
    ;;
esac
