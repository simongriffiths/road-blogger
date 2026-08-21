#!/usr/bin/env bash
set -euo pipefail

# authentication-spec-v1.md section 12's required-test table, made executable.
#
# That table existed as prose and had never been run against ROAD Blogger. Every assertion below
# names the row it implements, so the spec can be checked against the suite line by line.

source bin/assert-http.sh

PROTECTED_URL="${ORDS_ROOT_URL}/session/me/"
ADMIN_URL="${ORDS_ROOT_URL}/access/roles/"

status_of() {
  local url="$1" auth="${2-}" body_file status
  body_file="$(mktemp)"
  if [[ -n "${auth}" ]]; then
    status="$(curl -s -o "${body_file}" -w '%{http_code}' -H "Authorization: ${auth}" "${url}")"
  else
    status="$(curl -s -o "${body_file}" -w '%{http_code}' "${url}")"
  fi
  printf '%s|%s' "${status}" "$(cat "${body_file}")"
  rm -f "${body_file}"
}

check() {
  local description="$1" expected="$2" url="$3" auth="${4-}" result status body
  result="$(status_of "${url}" "${auth}")"
  status="${result%%|*}"
  body="${result#*|}"
  assert_http "${description}" "${expected}" "${status}" "${body}"
}

echo "[INFO] auth-conformance: authentication-spec-v1.md section 12"

# Row 1 needs no token and always runs -- it is the one assertion that holds even with no test
# credential configured, and it is the most important single row in the table.
check "s12: protected endpoint without token" 401 "${PROTECTED_URL}"

# Everything below needs a token. Skip cleanly rather than dying on an unset variable under `set -u`:
# a suite that crashes here reports nothing about the rows it never reached.
if [[ -z "${TEST_TOKEN:-}" ]]; then
  echo "[SKIP] s12: remaining rows - no TEST_TOKEN"
  echo "[SKIP]   Set ROAD_TEST_CLIENT_ID and ROAD_TEST_CLIENT_SECRET. See planning/auth0-manual-setup.md s9."
  echo "[INFO] auth-conformance complete (partial)"
  exit 0
fi

# Rows 2 and 3: a valid token reaches a protected endpoint. The token could not exist if Auth0 had
# refused to issue it, so a 200 here exercises both rows.
check "s12: protected endpoint with valid token" 200 "${PROTECTED_URL}" "Bearer ${TEST_TOKEN}"

# Row 4: invalid token. Two shapes, failing at different layers -- a structurally broken string, and
# a well-formed token whose signature does not verify.
check "s12: malformed token" 401 "${PROTECTED_URL}" "Bearer not-a-jwt"
check "s12: valid structure, bad signature" 401 "${PROTECTED_URL}" "Bearer ${TEST_TOKEN%.*}.AAAAinvalidsignatureAAAA"

# Row 6 (audience half): a token correctly signed by this tenant, carrying the right issuer, and
# meant for a DIFFERENT API. Only the audience differs, which is exactly the claim under test.
if [[ -n "${ROAD_WRONG_AUDIENCE:-}" ]]; then
  WRONG_AUD_TOKEN="$(bin/get-test-token.sh --audience "${ROAD_WRONG_AUDIENCE}")"
  check "s12: wrong audience" 401 "${PROTECTED_URL}" "Bearer ${WRONG_AUD_TOKEN}"
else
  echo "[SKIP] s12: wrong audience - ROAD_WRONG_AUDIENCE not set"
  echo "[SKIP]   Create a throwaway Auth0 API and set it. See planning/auth0-manual-setup.md s10."
fi

# Row 6 (issuer half): NOT COVERED, deliberately, and this is the honest position rather than a
# gap nobody noticed.
#
# Every token this tenant issues carries the same issuer. A token from any other source fails
# SIGNATURE validation first, so it would be rejected for the wrong reason and the assertion would
# pass while covering nothing. Closing this needs a second Auth0 tenant, which is not worth standing
# up for one row. Do NOT "fix" this by minting a locally-signed token.
echo "[SKIP] s12: wrong issuer - not testable within a single Auth0 tenant (documented gap)"

# Row 7: a valid token that lacks the required scope. THIS IS THE ROW THAT PROVES ORDS IS MATCHING
# SCOPE AT ALL, rather than admitting any validly-signed token from this tenant. Nothing before
# phase 8 established that.
if [[ -n "${TEST_TOKEN_NO_ADMIN:-}" ]]; then
  check "s12: valid token missing the required scope" 401 "${ADMIN_URL}" "Bearer ${TEST_TOKEN_NO_ADMIN}"
else
  echo "[SKIP] s12: missing scope - TEST_TOKEN_NO_ADMIN not set"
fi

echo "[INFO] auth-conformance complete"
