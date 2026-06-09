#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=bin/db-history-common.sh
source "${PROJECT_ROOT}/bin/db-history-common.sh"

usage() {
  cat >&2 <<'EOF'
Usage: bin/db-history-commit.sh <git-commit-prefix>
EOF
}

[[ $# -eq 1 ]] || { usage; exit 2; }

db_history_require_db

TERM="$1%"
TERM_SQL="$(db_history_quote "${TERM}")"

sqlite3 -header -column "${DB_HISTORY_FILE}" <<SQL
select
    run_ts as timestamp,
    env,
    status,
    script,
    git_commit,
    log_file
from runs
where git_commit like ${TERM_SQL}
order by run_ts desc;
SQL
