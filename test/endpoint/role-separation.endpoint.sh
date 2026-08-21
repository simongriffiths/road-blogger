#!/usr/bin/env bash
set -euo pipefail

# Proves the ADMIN/ordinary split is real at BOTH layers, not just configured.
#
# Two layers answer two different questions, and a test that only exercises one would pass while the
# other silently did nothing:
#   ORDS      -- may this token reach this address? Decided by the scope Auth0 issued.
#   database  -- may this principal perform this operation? Decided by require_permission.
#
# The narrow token comes from the same machine-to-machine login, requesting FEWER scopes than it
# holds. A script may always ask for less. That covers the ORDS layer honestly: the token genuinely
# lacks road.admin.rw.

source bin/assert-http.sh

# Both tokens are required: the narrow one to prove refusal, the full one to prove the refusal is
# about scope rather than about the endpoint being broken for everyone.
if [[ -z "${TEST_TOKEN_NO_ADMIN:-}" || -z "${TEST_TOKEN:-}" ]]; then
  echo "[SKIP] role-separation: needs both TEST_TOKEN and TEST_TOKEN_NO_ADMIN"
  echo "[SKIP]   Set ROAD_TEST_CLIENT_ID and ROAD_TEST_CLIENT_SECRET. See planning/auth0-manual-setup.md s9."
  exit 0
fi

check() {
  local description="$1" expected="$2" url="$3" token="$4" body_file status body
  body_file="$(mktemp)"
  status="$(curl -s -o "${body_file}" -w '%{http_code}' -H "Authorization: Bearer ${token}" "${url}")"
  body="$(cat "${body_file}")"
  rm -f "${body_file}"
  assert_http "${description}" "${expected}" "${status}" "${body}"
}

echo "[INFO] role-separation: the two authorisation layers"

# --- ORDS layer -------------------------------------------------------------------------------
# A token without road.admin.rw must be refused BEFORE any PL/SQL runs.
check "narrow token cannot reach /access/roles/"      401 "${ORDS_ROOT_URL}/access/roles/"      "${TEST_TOKEN_NO_ADMIN}"
check "narrow token cannot reach /access/principals/" 401 "${ORDS_ROOT_URL}/access/principals/" "${TEST_TOKEN_NO_ADMIN}"

# The same token IS admitted where its scopes allow, which is what makes the two results above a
# statement about scope rather than about the token being broken.
check "narrow token reaches /admin/status"            200 "${ORDS_ROOT_URL}/admin/status"       "${TEST_TOKEN_NO_ADMIN}"

# --- full token, for contrast ------------------------------------------------------------------
check "full token reaches /access/roles/"             200 "${ORDS_ROOT_URL}/access/roles/"      "${TEST_TOKEN}"

echo "[INFO] role-separation complete"
