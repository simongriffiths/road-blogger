#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROAD_CONFIG="${PROJECT_ROOT}/road.config"

usage() {
  cat >&2 <<'EOF'
Usage: bin/run-endpoint-tests.sh --env <dev|test|prod>
EOF
}

ENV_NAME=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      ENV_NAME="$2"
      shift 2
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done

if [[ -z "${ENV_NAME}" ]]; then
  usage
  exit 2
fi

case "${ENV_NAME}" in
  dev|test|prod) ;;
  *)
    echo "[ERROR] Unknown environment: ${ENV_NAME}" >&2
    usage
    exit 2
    ;;
esac

if [[ ! -f "${ROAD_CONFIG}" ]]; then
  echo "[ERROR] Missing road.config at ${ROAD_CONFIG}" >&2
  exit 2
fi

# shellcheck disable=SC1090
source "${ROAD_CONFIG}"

if [[ -z "${APP_NAME:-}" || -z "${UI_BASE_PATH:-}" || -z "${API_BASE_PATH:-}" ]]; then
  echo "[ERROR] road.config must define APP_NAME, UI_BASE_PATH, and API_BASE_PATH" >&2
  exit 2
fi

if [[ -z "${ROAD_ORDS_HOST:-}" ]]; then
  echo "[ERROR] ROAD_ORDS_HOST must be set" >&2
  exit 2
fi

HOST_BASE="${ROAD_ORDS_HOST%/}"
export ORDS_ROOT_URL="${HOST_BASE}/ords/${API_BASE_PATH}"

# --- authentication -----------------------------------------------------------------------------
#
# Read the values the DATABASE is actually configured with, rather than reconstructing the
# conventional ones from ROAD_AUTH0_DOMAIN. Those two agreeing is the whole point of
# test/endpoint/auth-config.endpoint.sh; rebuilding them here would compare a value to itself and
# pass against any live misconfiguration.
resolve_connection() {
  awk -F= -v env_name="$1" '
    /^[[:space:]]*($|#)/ { next }
    {
      key = $1
      value = substr($0, index($0, "=") + 1)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
      if (key == env_name) { print value; exit }
    }
  ' "${PROJECT_ROOT}/config/connections.conf"
}

DB_CONNECTION="$(resolve_connection "${ENV_NAME}")"
if [[ -z "${DB_CONNECTION}" ]]; then
  echo "[ERROR] No SQLcl connection mapped for '${ENV_NAME}' in config/connections.conf" >&2
  exit 2
fi

CONFIG_OUTPUT="$(sql -name "${DB_CONNECTION}" <<'SQLEOF'
whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback
set heading off feedback off pagesize 0 verify off echo off termout on linesize 32767
set serveroutput on size unlimited
begin
  for r in (select issuer, audience, jwk_url from user_ords_jwt_profile) loop
    dbms_output.put_line('CONFIG_BEGIN');
    dbms_output.put_line(r.jwk_url);
    dbms_output.put_line(r.issuer);
    dbms_output.put_line(r.audience);
    dbms_output.put_line('CONFIG_END');
  end loop;
end;
/
exit success
SQLEOF
)"

CONFIG_BLOCK="$(printf '%s\n' "${CONFIG_OUTPUT}" | sed -n '/CONFIG_BEGIN/,/CONFIG_END/p' | sed '1d;$d' | tr -d '\r')"
export CONFIGURED_JWK_URL="$(printf '%s\n' "${CONFIG_BLOCK}" | sed -n '1p')"
export CONFIGURED_ISSUER="$(printf '%s\n' "${CONFIG_BLOCK}" | sed -n '2p')"
export CONFIGURED_AUDIENCE="$(printf '%s\n' "${CONFIG_BLOCK}" | sed -n '3p')"

if [[ -z "${CONFIGURED_JWK_URL}" ]]; then
  echo "[ERROR] No ORDS JWT profile registered in ${ENV_NAME}" >&2
  echo "[ERROR] Run: bin/render-auth-config.sh --env ${ENV_NAME} && bin/run-sql.sh --env ${ENV_NAME} --script deploy/create/80_standalone.generated.sql" >&2
  exit 1
fi

# Two tokens, from the same machine-to-machine login. A script may request FEWER scopes than it
# holds, which is what makes the narrow one a genuine test of the ORDS scope check rather than of a
# broken credential.
if [[ -n "${ROAD_TEST_CLIENT_ID:-}" && -n "${ROAD_TEST_CLIENT_SECRET:-}" ]]; then
  export TEST_TOKEN="$("${PROJECT_ROOT}/bin/get-test-token.sh")"
  # From a SECOND application granted only session.me.read and blog.api -- not from a narrowed scope
  # request, which Auth0 ignores for client credentials (verified 20260821_200815: both tokens came
  # back carrying road.admin.rw).
  if [[ -n "${ROAD_TEST_VIEWER_CLIENT_ID:-}" && -n "${ROAD_TEST_VIEWER_CLIENT_SECRET:-}" ]]; then
    export TEST_TOKEN_NO_ADMIN="$("${PROJECT_ROOT}/bin/get-test-token.sh" --viewer)"
  else
    echo "[WARN] ROAD_TEST_VIEWER_CLIENT_ID / _SECRET not set - scope-check assertions will skip."
    echo "[WARN] See planning/auth0-manual-setup.md section 9a."
  fi

  # Report what each token ACTUALLY carries, rather than what it was asked for.
  #
  # Added after the missing-scope assertion failed on 20260821_200600: a token requested WITHOUT
  # road.admin.rw reached /access/roles/ and got 200. That has two possible causes with opposite
  # meanings -- Auth0 ignored the narrowed scope request, or ORDS is not matching scope at all --
  # and no amount of staring at HTTP status codes distinguishes them. The scope claim does.
  #
  # Printing the scope claim is safe: it is a list of permission names, not a credential. The tokens
  # themselves are never echoed.
  decode_scope() {
    python3 -c "
import base64, json, sys
seg = sys.argv[1].split('.')[1]
payload = json.loads(base64.urlsafe_b64decode(seg + '=' * (-len(seg) % 4)))
print(payload.get('scope') or '(no scope claim)')
" "$1"
  }

  echo "[INFO] TEST_TOKEN scope          : $(decode_scope "${TEST_TOKEN}")"

  if [[ -n "${TEST_TOKEN_NO_ADMIN:-}" ]]; then
    echo "[INFO] TEST_TOKEN_NO_ADMIN scope : $(decode_scope "${TEST_TOKEN_NO_ADMIN}")"

    # Refuse to run an assertion that cannot fail. If the "narrow" token is not actually narrow, the
    # scope-check tests would pass or fail for reasons unrelated to what they claim to prove.
    if decode_scope "${TEST_TOKEN_NO_ADMIN}" | grep -q 'road.admin.rw'; then
      echo "[ERROR] The viewer token carries road.admin.rw - it is not narrow." >&2
      echo "[ERROR] Check that the viewer application is granted ONLY session.me.read and blog.api" >&2
      echo "[ERROR] on its API Access -> Client Access tab. Refusing to run a meaningless test." >&2
      unset TEST_TOKEN_NO_ADMIN
    fi
  fi
else
  echo "[WARN] ROAD_TEST_CLIENT_ID / ROAD_TEST_CLIENT_SECRET not set"
  echo "[WARN] Authenticated tests will be skipped. See planning/auth0-manual-setup.md section 9."
fi
export UI_ROOT_URL="${HOST_BASE}/ords/${UI_BASE_PATH}/ui/${APP_NAME}"
export APP_NAME
export UI_BASE_PATH

TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
LOG_DIR="${PROJECT_ROOT}/logs/${ENV_NAME}/runs"
LOG_FILE="${LOG_DIR}/${TIMESTAMP}_endpoint_tests_$$.log"

mkdir -p "${LOG_DIR}"

echo "[INFO] ENV=${ENV_NAME}"
echo "[INFO] ORDS_ROOT_URL=${ORDS_ROOT_URL}"
echo "[INFO] UI_ROOT_URL=${UI_ROOT_URL}"
echo "[INFO] LOG_FILE=${LOG_FILE}"

bash "${PROJECT_ROOT}/test/endpoint/00_endpoint.sh" 2>&1 | tee "${LOG_FILE}"
