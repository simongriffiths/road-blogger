#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUTPUT_SQL="$(mktemp)"
trap 'rm -f "${OUTPUT_SQL}"' EXIT

cd "${PROJECT_ROOT}"

bin/index-hugo-content.sh \
  --env dev \
  --content-root test/fixtures/hugo-content \
  --source-label fixture-test \
  --base-url https://example.com \
  --language en \
  --output-sql "${OUTPUT_SQL}" \
  --dry-run

assert_contains() {
  local description="$1"
  local expected="$2"

  echo "[TEST] ${description}"
  if rg --fixed-strings --quiet "${expected}" "${OUTPUT_SQL}"; then
    echo "[PASS] Found expected SQL fragment"
  else
    echo "[FAIL] Missing SQL fragment: ${expected}" >&2
    exit 1
  fi
}

assert_not_contains() {
  local description="$1"
  local unexpected="$2"

  echo "[TEST] ${description}"
  if rg --fixed-strings --quiet "${unexpected}" "${OUTPUT_SQL}"; then
    echo "[FAIL] Unexpected SQL fragment: ${unexpected}" >&2
    exit 1
  else
    echo "[PASS] Fragment absent"
  fi
}

assert_contains "published post is included" "/posts/published-post/"
assert_contains "explicit URL is respected" "/custom/fixture-page/"
assert_contains "base URL becomes canonical URL" "https://example.com/posts/published-post/"
assert_contains "tags are serialized" '{"tags":["oracle","search"],"categories":["engineering"]}'
assert_contains "chunk upsert is generated" "site_search_api.upsert_chunk"
assert_contains "import is completed" "site_search_api.complete_import"
assert_not_contains "draft post is skipped" "/posts/draft-post/"
assert_not_contains "future post is skipped" "/posts/future-post/"

echo "[INFO] Indexer fixture test complete"
