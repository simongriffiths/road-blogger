#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

PARTIAL="${PROJECT_ROOT}/integrations/hugo/layouts/partials/search.html"
SCRIPT="${PROJECT_ROOT}/integrations/hugo/static/js/search.js"
CONTENT="${PROJECT_ROOT}/integrations/hugo/content/search.md"
SHORTCODE="${PROJECT_ROOT}/integrations/hugo/layouts/shortcodes/search.html"

assert_contains() {
  local description="$1"
  local file="$2"
  local expected="$3"

  echo "[TEST] ${description}"
  if rg --fixed-strings --quiet "${expected}" "${file}"; then
    echo "[PASS] Found expected fragment"
  else
    echo "[FAIL] Missing fragment: ${expected}" >&2
    exit 1
  fi
}

node --check "${SCRIPT}"

assert_contains "partial defines endpoint config" "${PARTIAL}" "ROAD_BLOGGER_SEARCH_ENDPOINT"
assert_contains "partial loads search script" "${PARTIAL}" "/js/search.js"
assert_contains "partial exposes search form" "${PARTIAL}" "road-search-form"
assert_contains "script calls query parameter" "${SCRIPT}" "?query="
assert_contains "script includes language parameter" "${SCRIPT}" "language="
assert_contains "script escapes rendered HTML" "${SCRIPT}" "escapeHtml"
assert_contains "script sanitises result URLs" "${SCRIPT}" "safePath"
assert_contains "script renders result links" "${SCRIPT}" "road-search-result__link"
assert_contains "script handles fetch failure" "${SCRIPT}" "Search failed. Please try again."
assert_contains "search page uses shortcode" "${CONTENT}" "{{< search >}}"
assert_contains "shortcode delegates to partial" "${SHORTCODE}" "partial \"search.html\""

echo "[INFO] Search snippet static test complete"
