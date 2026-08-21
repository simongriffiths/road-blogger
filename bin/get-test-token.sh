#!/usr/bin/env bash
set -euo pipefail

# Obtain an access token for the endpoint tests, without a browser.
#
# COMPLETELY REWRITTEN from road-cal's script of the same name. That version calls
# jwt_scaffold_auth_api.issue_token in the database, signing with a key the application holds, and
# takes --issuer / --audience / --ttl overrides to mint deliberately-wrong tokens for the negative
# conformance cases.
#
# None of that is available here, and that is the point of the whole exercise: ROAD Blogger holds no
# signing key. Auth0 issues every token. So this asks Auth0 for one, using the client-credentials
# grant -- a login for a script rather than a person, because the browser sign-in flow cannot run
# unattended.
#
# WHAT THIS MEANS FOR THE NEGATIVE CASES. A token signed by anything other than Auth0 fails
# SIGNATURE validation and is rejected before its issuer or audience is ever examined -- so a
# locally-minted "wrong issuer" token would pass the test while covering something else entirely.
# The honest substitutes:
#   wrong audience  -- a second, throwaway Auth0 API. Same tenant, same key, same issuer, different
#                      audience. Genuinely the case under test.
#   expired         -- that same API with a minimum token lifetime, then wait.
#   wrong issuer    -- NOT TESTABLE within one tenant. Recorded as a gap; see
#                      test/endpoint/auth-conformance.endpoint.sh.
#
# The client secret is a real password and the only one in this design. It lives in the environment,
# never in git.

usage() {
  cat >&2 <<'EOF'
Usage: bin/get-test-token.sh [--audience <id>] [--scope "<list>"] [--viewer]

Required environment variables:
  ROAD_AUTH0_DOMAIN            e.g. dev-w22pb5hyqzah8s5o.uk.auth0.com
  ROAD_TEST_CLIENT_ID          the full-permission test application's client id
  ROAD_TEST_CLIENT_SECRET      its secret. Never commit this.

Optional:
  ROAD_AUTH0_AUDIENCE          default audience when --audience is not given
  ROAD_TEST_VIEWER_CLIENT_ID     } a SECOND application, granted only session.me.read and
  ROAD_TEST_VIEWER_CLIENT_SECRET } blog.api. Selected with --viewer.

--viewer exists because --scope does NOT work. Verified 2026-08-21: Auth0 ignored a narrowed scope
request on a client-credentials grant and returned every permission the application holds. The only
way to obtain a genuinely narrow token here is a genuinely narrow APPLICATION -- which is also
stronger, because that credential is INCAPABLE of minting an administrative token however the test
is written.

Prints the access token on stdout and nothing else, so it can be captured directly:
  TOKEN="$(bin/get-test-token.sh)"
EOF
}

AUDIENCE="${ROAD_AUTH0_AUDIENCE:-}"
SCOPE=""
USE_VIEWER="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --audience)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      AUDIENCE="$2"; shift 2 ;;
    --scope)
      # Retained for the wrong-audience case, where the audience is what varies. Do NOT use it to
      # narrow permissions: Auth0 ignores it for client credentials. Use --viewer.
      [[ $# -ge 2 ]] || { usage; exit 2; }
      SCOPE="$2"; shift 2 ;;
    --viewer)
      USE_VIEWER="true"; shift ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      usage; exit 2 ;;
  esac
done

if [[ "${USE_VIEWER}" == "true" ]]; then
  CLIENT_ID="${ROAD_TEST_VIEWER_CLIENT_ID:-}"
  CLIENT_SECRET="${ROAD_TEST_VIEWER_CLIENT_SECRET:-}"
  MISSING="ROAD_TEST_VIEWER_CLIENT_ID / ROAD_TEST_VIEWER_CLIENT_SECRET"
else
  CLIENT_ID="${ROAD_TEST_CLIENT_ID:-}"
  CLIENT_SECRET="${ROAD_TEST_CLIENT_SECRET:-}"
  MISSING="ROAD_TEST_CLIENT_ID / ROAD_TEST_CLIENT_SECRET"
fi

if [[ -z "${ROAD_AUTH0_DOMAIN:-}" ]]; then
  echo "[ERROR] ROAD_AUTH0_DOMAIN must be set" >&2
  usage; exit 2
fi

if [[ -z "${CLIENT_ID}" || -z "${CLIENT_SECRET}" ]]; then
  echo "[ERROR] ${MISSING} must be set" >&2
  usage; exit 2
fi

if [[ -z "${AUDIENCE}" ]]; then
  echo "[ERROR] No audience: set ROAD_AUTH0_AUDIENCE or pass --audience" >&2
  exit 2
fi

BODY="$(python3 - "$CLIENT_ID" "$CLIENT_SECRET" "$AUDIENCE" "$SCOPE" <<'PY'
import json, sys
client_id, secret, audience, scope = sys.argv[1:5]
payload = {
    "grant_type": "client_credentials",
    "client_id": client_id,
    "client_secret": secret,
    "audience": audience,
}
if scope:
    payload["scope"] = scope
print(json.dumps(payload))
PY
)"

RESPONSE="$(curl -s --request POST \
  --url "https://${ROAD_AUTH0_DOMAIN}/oauth/token" \
  --header 'content-type: application/json' \
  --data "${BODY}")"

python3 - "$RESPONSE" <<'PY'
import json, sys
try:
    data = json.loads(sys.argv[1])
except ValueError:
    print("[ERROR] Auth0 returned a non-JSON response:", file=sys.stderr)
    print(sys.argv[1][:500], file=sys.stderr)
    raise SystemExit(1)

if "access_token" not in data:
    print("[ERROR] No access_token in the response:", file=sys.stderr)
    print(json.dumps(data, indent=2), file=sys.stderr)
    raise SystemExit(1)

# stdout carries the token and nothing else, so callers can capture it directly.
print(data["access_token"])
PY
