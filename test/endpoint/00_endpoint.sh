#!/usr/bin/env bash
set -euo pipefail

source bin/assert-http.sh

echo "[INFO] Starting endpoint tests"

# Authentication configuration FIRST, before anything that depends on a working token. A wrong key
# address makes every later test fail with a generic 401 that says nothing about the cause.
bash test/endpoint/auth-config.endpoint.sh
bash test/endpoint/auth-conformance.endpoint.sh
bash test/endpoint/role-separation.endpoint.sh

bash test/endpoint/subscriber.endpoint.sh
bash test/endpoint/analytics.endpoint.sh
bash test/endpoint/search.endpoint.sh
bash test/endpoint/tracker.endpoint.sh
bash test/endpoint/admin.endpoint.sh
bash test/endpoint/deploy-upload.endpoint.sh
echo "[INFO] Endpoint tests complete"
