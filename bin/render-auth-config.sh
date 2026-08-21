#!/usr/bin/env bash
set -euo pipefail

# Render deploy/create/80_standalone.sql.tmpl into 80_standalone.generated.sql, substituting the
# Auth0 values for the target environment.
#
# Adapted from road-cal's script of the same name, and simpler than it. road-cal's scaffold served
# its own key document, so the key address depended on which database the app ran on. Auth0 serves
# it, so the key address depends only on the Auth0 tenant -- one input yields both derived values,
# and moving the application between databases changes nothing here.
#
# Two values are read from the environment and neither has a default. A plausible-but-wrong default
# is exactly how road-cal's outage survived undetected from one instance into another.

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPLATE="${PROJECT_ROOT}/deploy/create/80_standalone.sql.tmpl"
OUTPUT="${PROJECT_ROOT}/deploy/create/80_standalone.generated.sql"

usage() {
  cat >&2 <<'EOF'
Usage: bin/render-auth-config.sh --env <dev|test|prod>

Required environment variables:
  ROAD_AUTH0_DOMAIN     Auth0 tenant domain, no scheme and no trailing slash.
                        Example: dev-w22pb5hyqzah8s5o.uk.auth0.com
  ROAD_AUTH0_AUDIENCE   The Auth0 API Identifier. A logical name, not a real address.
                        Example: https://api.roadblogger.simongriffiths.io

Derived from ROAD_AUTH0_DOMAIN, so there is nothing else to set:
  issuer    https://<domain>/                         (the trailing slash matters)
  jwk_url   https://<domain>/.well-known/jwks.json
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
  dev|test|prod)
    ;;
  *)
    echo "[ERROR] Unknown environment: ${ENV_NAME}" >&2
    usage
    exit 2
    ;;
esac

if [[ ! -f "${TEMPLATE}" ]]; then
  echo "[ERROR] Missing template: ${TEMPLATE}" >&2
  exit 2
fi

if [[ -z "${ROAD_AUTH0_DOMAIN:-}" ]]; then
  echo "[ERROR] ROAD_AUTH0_DOMAIN must be set, for example dev-w22pb5hyqzah8s5o.uk.auth0.com" >&2
  echo "[ERROR] There is deliberately no default" >&2
  exit 2
fi

if [[ -z "${ROAD_AUTH0_AUDIENCE:-}" ]]; then
  echo "[ERROR] ROAD_AUTH0_AUDIENCE must be set to the Auth0 API Identifier" >&2
  echo "[ERROR] There is deliberately no default" >&2
  exit 2
fi

# Reject a domain carrying a scheme or a trailing slash rather than silently producing a doubled
# scheme in the issuer, which would fail validation with a generic 401.
case "${ROAD_AUTH0_DOMAIN}" in
  http://*|https://*)
    echo "[ERROR] ROAD_AUTH0_DOMAIN must not include a scheme: ${ROAD_AUTH0_DOMAIN}" >&2
    exit 2
    ;;
  */)
    echo "[ERROR] ROAD_AUTH0_DOMAIN must not end with a slash: ${ROAD_AUTH0_DOMAIN}" >&2
    exit 2
    ;;
esac

# The trailing slash is part of the issuer Auth0 puts in every token. Without it ORDS compares two
# strings that differ by one character and rejects every token.
ISSUER="https://${ROAD_AUTH0_DOMAIN}/"
JWK_URL="https://${ROAD_AUTH0_DOMAIN}/.well-known/jwks.json"
AUDIENCE="${ROAD_AUTH0_AUDIENCE}"

sql_escape() {
  printf "%s" "$1" | sed "s/'/''/g"
}

ISSUER_SQL="$(sql_escape "${ISSUER}")"
JWK_URL_SQL="$(sql_escape "${JWK_URL}")"
AUDIENCE_SQL="$(sql_escape "${AUDIENCE}")"

CONTENT="$(cat "${TEMPLATE}")"
CONTENT="${CONTENT//@@ROAD_AUTH0_ISSUER@@/${ISSUER_SQL}}"
CONTENT="${CONTENT//@@ROAD_AUTH0_AUDIENCE@@/${AUDIENCE_SQL}}"
CONTENT="${CONTENT//@@ROAD_AUTH0_JWK_URL@@/${JWK_URL_SQL}}"

if [[ "${CONTENT}" == *"@@ROAD_"* ]]; then
  echo "[ERROR] Unsubstituted placeholder remains in rendered output:" >&2
  printf '%s\n' "${CONTENT}" | grep -o '@@ROAD_[A-Z0-9_]*@@' | sort -u >&2
  exit 1
fi

printf '%s\n' "${CONTENT}" > "${OUTPUT}"

echo "[INFO] ENV=${ENV_NAME}"
echo "[INFO] ISSUER=${ISSUER}"
echo "[INFO] AUDIENCE=${AUDIENCE}"
echo "[INFO] JWK_URL=${JWK_URL}"
echo "[INFO] RENDERED=${OUTPUT#"${PROJECT_ROOT}/"}"
