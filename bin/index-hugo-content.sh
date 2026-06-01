#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INDEXER_SCRIPT="${PROJECT_ROOT}/bin/index-hugo-content.mjs"
RUN_SQL_SCRIPT="${PROJECT_ROOT}/bin/run-sql.sh"

usage() {
  cat >&2 <<'EOF'
Usage: bin/index-hugo-content.sh --env <dev|test|prod> --content-root <path> [options]

Options:
  --source-label <label>   Label recorded on the import run.
  --base-url <url>         Optional canonical URL base.
  --language <code>        Default language when front matter does not specify one.
  --default-language <code>
                          Hugo defaultContentLanguage; strips this top-level
                          language folder unless --default-language-in-subdir is set.
  --default-language-in-subdir
                          Keep the default language folder in generated URLs.
  --include-future         Include future-dated content.
  --output-sql <file>      Write generated SQL to this file.
  --dry-run                Generate SQL and print summary, but do not execute it.
EOF
}

ENV_NAME=""
CONTENT_ROOT=""
SOURCE_LABEL=""
BASE_URL=""
LANGUAGE=""
DEFAULT_LANGUAGE=""
DEFAULT_LANGUAGE_IN_SUBDIR="N"
INCLUDE_FUTURE="N"
OUTPUT_SQL=""
DRY_RUN="N"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      ENV_NAME="$2"
      shift 2
      ;;
    --content-root)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      CONTENT_ROOT="$2"
      shift 2
      ;;
    --source-label)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      SOURCE_LABEL="$2"
      shift 2
      ;;
    --base-url)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      BASE_URL="$2"
      shift 2
      ;;
    --language)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      LANGUAGE="$2"
      shift 2
      ;;
    --default-language)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      DEFAULT_LANGUAGE="$2"
      shift 2
      ;;
    --default-language-in-subdir)
      DEFAULT_LANGUAGE_IN_SUBDIR="Y"
      shift
      ;;
    --include-future)
      INCLUDE_FUTURE="Y"
      shift
      ;;
    --output-sql)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      OUTPUT_SQL="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN="Y"
      shift
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done

if [[ -z "${ENV_NAME}" || -z "${CONTENT_ROOT}" ]]; then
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

if [[ ! -f "${INDEXER_SCRIPT}" ]]; then
  echo "[ERROR] Missing indexer script: ${INDEXER_SCRIPT}" >&2
  exit 2
fi

if ! command -v node >/dev/null 2>&1; then
  echo "[ERROR] node not found on PATH" >&2
  exit 127
fi

if [[ "${CONTENT_ROOT}" = /* ]]; then
  RESOLVED_CONTENT_ROOT="${CONTENT_ROOT}"
else
  RESOLVED_CONTENT_ROOT="${PROJECT_ROOT}/${CONTENT_ROOT}"
fi

if [[ ! -d "${RESOLVED_CONTENT_ROOT}" ]]; then
  echo "[ERROR] Content root not found: ${CONTENT_ROOT}" >&2
  exit 2
fi

if [[ -z "${OUTPUT_SQL}" ]]; then
  TEMP_DIR="$(mktemp -d)"
  trap 'rm -rf "${TEMP_DIR}"' EXIT
  OUTPUT_SQL="${TEMP_DIR}/index_hugo_content.sql"
elif [[ "${OUTPUT_SQL}" != /* ]]; then
  OUTPUT_SQL="${PROJECT_ROOT}/${OUTPUT_SQL}"
fi

NODE_ARGS=(
  "${INDEXER_SCRIPT}"
  "--content-root" "${RESOLVED_CONTENT_ROOT}"
  "--output-sql" "${OUTPUT_SQL}"
)

if [[ -n "${SOURCE_LABEL}" ]]; then
  NODE_ARGS+=("--source-label" "${SOURCE_LABEL}")
fi

if [[ -n "${BASE_URL}" ]]; then
  NODE_ARGS+=("--base-url" "${BASE_URL}")
fi

if [[ -n "${LANGUAGE}" ]]; then
  NODE_ARGS+=("--language" "${LANGUAGE}")
fi

if [[ -n "${DEFAULT_LANGUAGE}" ]]; then
  NODE_ARGS+=("--default-language" "${DEFAULT_LANGUAGE}")
fi

if [[ "${DEFAULT_LANGUAGE_IN_SUBDIR}" = "Y" ]]; then
  NODE_ARGS+=("--default-language-in-subdir")
fi

if [[ "${INCLUDE_FUTURE}" = "Y" ]]; then
  NODE_ARGS+=("--include-future")
fi

node "${NODE_ARGS[@]}"

echo "[INFO] SQL_FILE=${OUTPUT_SQL}"

if [[ "${DRY_RUN}" = "Y" ]]; then
  echo "[INFO] DRY_RUN=Y"
  exit 0
fi

if [[ ! -x "${RUN_SQL_SCRIPT}" ]]; then
  echo "[ERROR] Missing executable SQL runner: ${RUN_SQL_SCRIPT}" >&2
  exit 2
fi

"${RUN_SQL_SCRIPT}" --env "${ENV_NAME}" --script "${OUTPUT_SQL}" --log-level normal
