#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_SQL_SCRIPT="${PROJECT_ROOT}/bin/run-sql.sh"
DEFAULT_MANIFEST="${PROJECT_ROOT}/models/all-minilm-l6-v2.manifest.json"
DEFAULT_CACHE_DIR="${PROJECT_ROOT}/.model-cache"

usage() {
  cat >&2 <<'EOF'
Usage: bin/install-embedding-model.sh --env <dev|test|prod> [--manifest <file>] [--cache-dir <dir>]
EOF
}

sql_escape() {
  printf "%s" "$1" | sed "s/'/''/g"
}

ENV_NAME=""
MANIFEST_PATH="${DEFAULT_MANIFEST}"
CACHE_DIR="${DEFAULT_CACHE_DIR}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      ENV_NAME="$2"
      shift 2
      ;;
    --manifest)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      MANIFEST_PATH="$2"
      shift 2
      ;;
    --cache-dir)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      CACHE_DIR="$2"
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

if [[ ! -f "${MANIFEST_PATH}" ]]; then
  echo "[ERROR] Manifest not found: ${MANIFEST_PATH}" >&2
  exit 2
fi

if [[ ! -x "${RUN_SQL_SCRIPT}" ]]; then
  echo "[ERROR] Missing executable SQL runner: ${RUN_SQL_SCRIPT}" >&2
  exit 2
fi

for cmd in curl jq shasum xxd; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "[ERROR] Required command not found on PATH: ${cmd}" >&2
    exit 127
  fi
done

MODEL_NAME="$(jq -r '.model_name' "${MANIFEST_PATH}")"
SOURCE_URL="$(jq -r '.source_url' "${MANIFEST_PATH}")"
CHECKSUM="$(jq -r '.checksum_sha256' "${MANIFEST_PATH}")"
DIMENSION="$(jq -r '.dimension' "${MANIFEST_PATH}")"
DISTANCE="$(jq -r '.distance' "${MANIFEST_PATH}")"
METADATA_JSON="$(jq -c '.metadata' "${MANIFEST_PATH}")"

if [[ -z "${MODEL_NAME}" || "${MODEL_NAME}" = "null" ]]; then
  echo "[ERROR] Manifest must define model_name" >&2
  exit 2
fi

if [[ -z "${SOURCE_URL}" || "${SOURCE_URL}" = "null" ]]; then
  echo "[ERROR] Manifest must define source_url" >&2
  exit 2
fi

if [[ -z "${CHECKSUM}" || "${CHECKSUM}" = "null" ]]; then
  echo "[ERROR] Manifest must define checksum_sha256" >&2
  exit 2
fi

mkdir -p "${CACHE_DIR}"

MODEL_FILE="${CACHE_DIR}/${MODEL_NAME}.onnx"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TEMP_DIR}"' EXIT

echo "[INFO] ENV=${ENV_NAME}"
echo "[INFO] MODEL_NAME=${MODEL_NAME}"
echo "[INFO] DIMENSION=${DIMENSION}"
echo "[INFO] DISTANCE=${DISTANCE}"
echo "[INFO] MANIFEST=${MANIFEST_PATH}"
echo "[INFO] CACHE_FILE=${MODEL_FILE}"

if [[ ! -f "${MODEL_FILE}" ]]; then
  echo "[INFO] DOWNLOAD=${SOURCE_URL}"
  curl --fail --location --output "${MODEL_FILE}.tmp" "${SOURCE_URL}"
  mv "${MODEL_FILE}.tmp" "${MODEL_FILE}"
fi

ACTUAL_CHECKSUM="$(shasum -a 256 "${MODEL_FILE}" | awk '{print $1}')"
if [[ "${ACTUAL_CHECKSUM}" != "${CHECKSUM}" ]]; then
  echo "[ERROR] Checksum mismatch for ${MODEL_FILE}" >&2
  echo "[ERROR] Expected: ${CHECKSUM}" >&2
  echo "[ERROR] Actual:   ${ACTUAL_CHECKSUM}" >&2
  exit 1
fi

echo "[INFO] CHECKSUM_OK=${ACTUAL_CHECKSUM}"

MODEL_SIZE="$(wc -c < "${MODEL_FILE}" | tr -d '[:space:]')"
SAFE_MODEL_NAME="$(sql_escape "${MODEL_NAME}")"
SAFE_METADATA_JSON="$(sql_escape "${METADATA_JSON}")"
TEMP_SQL="${TEMP_DIR}/install_${MODEL_NAME}.sql"

cat > "${TEMP_SQL}" <<EOF
whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback
set define off
set serveroutput on size unlimited

begin
  execute immediate 'drop table road_model_install_stage purge';
exception
  when others then
    if sqlcode != -942 then
      raise;
    end if;
end;
/

create global temporary table road_model_install_stage (
  model_name varchar2(128) primary key,
  model_blob blob not null
) on commit preserve rows;

declare
  l_model_count number;
  l_model_blob blob;
begin
  select count(*)
    into l_model_count
    from user_mining_models
   where model_name = upper('${SAFE_MODEL_NAME}');

  if l_model_count > 0 then
    dbms_output.put_line('MODEL_EXISTS=${SAFE_MODEL_NAME}');
    return;
  end if;

  insert into road_model_install_stage (model_name, model_blob)
  values ('${SAFE_MODEL_NAME}', empty_blob())
  returning model_blob into l_model_blob;
end;
/
EOF

chunk_count=0
block_count=0
{
  echo "declare"
  echo "  l_model_blob blob;"
  echo "begin"
  echo "  select model_blob"
  echo "    into l_model_blob"
  echo "    from road_model_install_stage"
  echo "   where model_name = '${SAFE_MODEL_NAME}'"
  echo "   for update;"
  echo "  dbms_lob.open(l_model_blob, dbms_lob.lob_readwrite);"
} >> "${TEMP_SQL}"

while IFS= read -r chunk; do
  printf "  dbms_lob.writeappend(l_model_blob, utl_raw.length(hextoraw('%s')), hextoraw('%s'));\n" "${chunk}" "${chunk}" >> "${TEMP_SQL}"
  chunk_count=$((chunk_count + 1))

  if (( chunk_count % 100 == 0 )); then
    {
      echo "  dbms_lob.close(l_model_blob);"
      echo "exception"
      echo "  when no_data_found then"
      echo "    null;"
      echo "end;"
      echo "/"
      echo
      echo "declare"
      echo "  l_model_blob blob;"
      echo "begin"
      echo "  select model_blob"
      echo "    into l_model_blob"
      echo "    from road_model_install_stage"
      echo "   where model_name = '${SAFE_MODEL_NAME}'"
      echo "   for update;"
      echo "  dbms_lob.open(l_model_blob, dbms_lob.lob_readwrite);"
    } >> "${TEMP_SQL}"
    block_count=$((block_count + 1))
  fi
done < <(xxd -p -c 2000 "${MODEL_FILE}")

cat >> "${TEMP_SQL}" <<EOF
  dbms_lob.close(l_model_blob);
exception
  when no_data_found then
    null;
end;
/

declare
  l_model_count number;
  l_model_blob blob;
begin
  select count(*)
    into l_model_count
    from user_mining_models
   where model_name = upper('${SAFE_MODEL_NAME}');

  if l_model_count > 0 then
    dbms_output.put_line('MODEL_EXISTS=${SAFE_MODEL_NAME}');
    return;
  end if;

  select model_blob
    into l_model_blob
    from road_model_install_stage
   where model_name = '${SAFE_MODEL_NAME}';

  dbms_vector.load_onnx_model(
    model_name => '${SAFE_MODEL_NAME}',
    model_data => l_model_blob,
    metadata   => json('${SAFE_METADATA_JSON}')
  );

  app_config_api.set_value('EMBEDDING_PROVIDER', 'database');
  app_config_api.set_value('EMBEDDING_MODEL', '${SAFE_MODEL_NAME}');
  app_config_api.set_value('EMBEDDING_DIMENSIONS', '${DIMENSION}');
  app_config_api.set_value('EMBEDDING_DISTANCE', '${DISTANCE}');

  commit;
  dbms_output.put_line('MODEL_LOADED=${SAFE_MODEL_NAME}');
end;
/

drop table road_model_install_stage purge;
EOF

echo "[INFO] MODEL_SIZE_BYTES=${MODEL_SIZE}"
echo "[INFO] SQL_UPLOAD_CHUNKS=${chunk_count}"
echo "[INFO] SQL_UPLOAD_BLOCKS=$((block_count + 1))"
echo "[INFO] SQLCL_JAVA_HEAP=${ROAD_MODEL_SQLCL_JAVA_TOOL_OPTIONS:--Xmx2g}"
echo "[INFO] Uploading model to Oracle. This can take several minutes."
JAVA_TOOL_OPTIONS="${ROAD_MODEL_SQLCL_JAVA_TOOL_OPTIONS:--Xmx2g}" \
  "${RUN_SQL_SCRIPT}" --env "${ENV_NAME}" --script "${TEMP_SQL}" --log-level normal
