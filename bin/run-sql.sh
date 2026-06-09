#!/usr/bin/env bash
set -euo pipefail

# Configure tool locations relative to the project root.
SQLCL_BIN="${SQLCL_BIN:-sql}"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DB_HISTORY_COMMON="${PROJECT_ROOT}/bin/db-history-common.sh"

if [[ -f "${DB_HISTORY_COMMON}" ]]; then
  # shellcheck source=bin/db-history-common.sh
  source "${DB_HISTORY_COMMON}"
fi

# Print the accepted command-line contract.
usage() {
  cat >&2 <<'EOF'
Usage: bin/run-sql.sh --env <dev|test|prod> --script <file.sql> [--log-level normal|debug]
EOF
}

ENV_NAME=""
SCRIPT_ARG=""
LOG_LEVEL="normal"

# Parse required environment and script arguments.
while [[ $# -gt 0 ]]; do
  case "$1" in
    --env)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      ENV_NAME="$2"
      shift 2
      ;;
    --script)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      SCRIPT_ARG="$2"
      shift 2
      ;;
    --log-level)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      LOG_LEVEL="$2"
      shift 2
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done

# Reject incomplete or invalid invocation parameters early.
if [[ -z "${ENV_NAME}" || -z "${SCRIPT_ARG}" ]]; then
  usage
  exit 2
fi

if [[ "${LOG_LEVEL}" != "normal" && "${LOG_LEVEL}" != "debug" ]]; then
  echo "[ERROR] Invalid log level: ${LOG_LEVEL}" >&2
  usage
  exit 2
fi

# Map the logical environment to its saved SQLcl connection.
case "${ENV_NAME}" in
  dev)
    CONNECTION="road_blogger_free_dev"
    ;;
  test)
    CONNECTION="app_test"
    ;;
  prod)
    CONNECTION="app_prod"
    ;;
  *)
    echo "[ERROR] Unknown environment: ${ENV_NAME}" >&2
    usage
    exit 2
    ;;
esac

if [[ "${ENV_NAME}" = "prod" && "${ALLOW_PROD_SQL:-}" != "yes" ]]; then
  echo "[ERROR] Production SQL execution requires ALLOW_PROD_SQL=yes" >&2
  exit 2
fi

# Resolve the script path so callers can use absolute or project-relative paths.
if [[ "${SCRIPT_ARG}" = /* ]]; then
  SCRIPT_PATH="${SCRIPT_ARG}"
else
  SCRIPT_PATH="${PROJECT_ROOT}/${SCRIPT_ARG}"
fi

# Fail before execution if the target script or SQLcl binary is missing.
if [[ ! -f "${SCRIPT_PATH}" ]]; then
  echo "[ERROR] SQL script not found: ${SCRIPT_ARG}" >&2
  exit 2
fi

if ! command -v "${SQLCL_BIN}" >/dev/null 2>&1; then
  echo "[ERROR] SQLcl binary not found on PATH: ${SQLCL_BIN}" >&2
  exit 127
fi

script_sha256() {
  if [[ -n "${SCRIPT_SHA256:-}" ]]; then
    printf '%s\n' "${SCRIPT_SHA256}"
  elif declare -F db_history_hash_file >/dev/null 2>&1; then
    db_history_hash_file "${SCRIPT_PATH}"
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "${SCRIPT_PATH}" | awk '{print $1}'
  elif command -v sha256sum >/dev/null 2>&1; then
    sha256sum "${SCRIPT_PATH}" | awk '{print $1}'
  else
    printf 'unavailable\n'
  fi
}

extract_intent() {
  awk '
    /^[[:space:]]*--[[:space:]]*INTENT:[[:space:]]*$/ {
      inside = 1
      next
    }
    /^[[:space:]]*--[[:space:]]*END[[:space:]]+INTENT[[:space:]]*$/ {
      exit
    }
    inside {
      line = $0
      sub(/^[[:space:]]*--[[:space:]]?/, "", line)
      print line
    }
  ' "${SCRIPT_PATH}"
}

git_commit() {
  if git -C "${PROJECT_ROOT}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git -C "${PROJECT_ROOT}" rev-parse --short HEAD 2>/dev/null || printf 'unknown\n'
  else
    printf 'unknown\n'
  fi
}

git_dirty() {
  if git -C "${PROJECT_ROOT}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if [[ -n "$(git -C "${PROJECT_ROOT}" status --porcelain 2>/dev/null)" ]]; then
      printf 'true\n'
    else
      printf 'false\n'
    fi
  else
    printf 'unknown\n'
  fi
}

# Build a collision-free log file name using the resolved script name.
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
SCRIPT_NAME="$(basename "${SCRIPT_PATH}")"
SCRIPT_STEM="${SCRIPT_NAME%.sql}"
RUN_ID="${TIMESTAMP}_${SCRIPT_STEM}_$$"
LOG_DIR="${PROJECT_ROOT}/logs/${ENV_NAME}/runs"
LOG_FILE="${LOG_DIR}/${RUN_ID}.log"
SCRIPT_SHA256="$(script_sha256)"
GIT_COMMIT="$(git_commit)"
GIT_DIRTY="$(git_dirty)"
INTENT_TEXT="$(extract_intent)"

if ! mkdir -p "${LOG_DIR}"; then
  echo "[ERROR] Failed to create log directory: ${LOG_DIR}" >&2
  exit 2
fi

# In debug mode mirror SQLcl output to the console; otherwise log only.
if [[ "${LOG_LEVEL}" = "debug" ]]; then
  ECHO_SETTING="set echo on"
  TEE_STDOUT="/dev/fd/1"
else
  ECHO_SETTING="set echo off"
  TEE_STDOUT="/dev/null"
fi

# Write a stable log header before invoking SQLcl.
cat >"${LOG_FILE}" <<EOF
[INFO] START

[INFO] RUN_ID=${RUN_ID}
[INFO] ENV=${ENV_NAME}
[INFO] CONNECTION=${CONNECTION}
[INFO] SCRIPT=${SCRIPT_ARG}
[INFO] SCRIPT_PATH=${SCRIPT_PATH}
[INFO] SCRIPT_SHA256=${SCRIPT_SHA256}
[INFO] GIT_COMMIT=${GIT_COMMIT}
[INFO] GIT_DIRTY=${GIT_DIRTY}
[INFO] LOG_LEVEL=${LOG_LEVEL}
[INFO] TIMESTAMP=${TIMESTAMP}
[INFO] LOG_FILE=${LOG_FILE}

[INTENT]
${INTENT_TEXT}
[END INTENT]

[ACTION]
EOF

echo "[INFO] START"
echo "[INFO] RUN_ID=${RUN_ID}"
echo "[INFO] ENV=${ENV_NAME}"
echo "[INFO] CONNECTION=${CONNECTION}"
echo "[INFO] SCRIPT=${SCRIPT_ARG}"
echo "[INFO] LOG_FILE=${LOG_FILE}"
echo "[INFO] LOG_LEVEL=${LOG_LEVEL}"

# Run the target script inside a controlled SQLcl session and capture all output.
set +e
"${SQLCL_BIN}" -name "${CONNECTION}" 2>&1 <<EOF | tee -a "${LOG_FILE}" >"${TEE_STDOUT}"
whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback
set feedback on
set timing on
set serveroutput on size unlimited
set define off
set sqlblanklines on
${ECHO_SETTING}
@${SCRIPT_PATH}
prompt [INFO] USER_ERRORS_CHECK
select
    name,
    type,
    line,
    position,
    text
from user_errors
order by
    name,
    type,
    sequence;
exit success
EOF
SQLCL_EXIT=$?
set -e

# Treat known SQLcl connection failures as hard failures even if SQLcl returns zero.
if [[ "${SQLCL_EXIT}" -eq 0 ]] && grep -Eq '(^SP2-|^Unknown connection\b)' "${LOG_FILE}"; then
  SQLCL_EXIT=1
fi

# Append the final execution status to the log and console summary.
if [[ "${SQLCL_EXIT}" -eq 0 ]]; then
  STATUS="SUCCESS"
else
  STATUS="FAILURE"
fi

cat >>"${LOG_FILE}" <<EOF
[OUTCOME]
STATUS=${STATUS}
SQLCL_EXIT=${SQLCL_EXIT}

[INFO] SQLCL_EXIT=${SQLCL_EXIT}
[INFO] END
EOF

if [[ "${STATUS}" = "SUCCESS" ]]; then
  echo "[INFO] SUCCESS"
else
  echo "[ERROR] FAILURE"
fi
echo "[INFO] SQLCL_EXIT=${SQLCL_EXIT}"

if declare -F db_history_store_run >/dev/null 2>&1 && command -v sqlite3 >/dev/null 2>&1; then
  if "${PROJECT_ROOT}/bin/db-history-init.sh" --schema-only >/dev/null 2>&1; then
    LOG_SHA256="$(db_history_hash_file "${LOG_FILE}")"
    KEY_ERRORS="$(grep -E '(^ORA-[0-9]+|^PLS-[0-9]+|^SP2-|^Unknown connection\b)' "${LOG_FILE}" 2>/dev/null | head -5 | tr '\n' ' ' || true)"
    ACTION_EXCERPT="$(
      awk '
        /^\[ACTION\]$/ { inside = 1; next }
        /^\[OUTCOME\]$/ { exit }
        inside && NF {
          print
          count++
          if (count == 3) {
            exit
          }
        }
      ' "${LOG_FILE}" | tr '\n' ' ' | cut -c1-240
    )"
    SUMMARY="${SCRIPT_ARG} ${STATUS} on ${ENV_NAME} at ${GIT_COMMIT}."
    if [[ -n "${KEY_ERRORS}" ]]; then
      SUMMARY="${SUMMARY} Errors: ${KEY_ERRORS}"
    fi
    if [[ -n "${ACTION_EXCERPT}" ]]; then
      SUMMARY="${SUMMARY} Excerpt: ${ACTION_EXCERPT}"
    fi
    if ! db_history_store_run \
      "${RUN_ID}" \
      "${TIMESTAMP}" \
      "${ENV_NAME}" \
      "${CONNECTION}" \
      "${SCRIPT_ARG}" \
      "${SCRIPT_PATH}" \
      "${SCRIPT_SHA256}" \
      "${GIT_COMMIT}" \
      "${GIT_DIRTY}" \
      "${STATUS}" \
      "${SQLCL_EXIT}" \
      "${INTENT_TEXT}" \
      "${SUMMARY}" \
      "${LOG_FILE}" \
      "${LOG_SHA256}"; then
      echo "[WARN] Failed to store database run history in SQLite" >&2
    fi
  else
    echo "[WARN] Failed to initialise database run history store" >&2
  fi
else
  echo "[WARN] sqlite3 unavailable; database run history was not indexed" >&2
fi

exit "${SQLCL_EXIT}"
