---
name: database-engineering-memory
description: Provides searchable engineering memory for Oracle database development using run-sql.sh logs and a rebuildable .codex/db-history.sqlite query store. Use when Codex plans, changes, tests, deploys, or debugs Oracle SQL, PL/SQL, ORDS, or schema work; before executing SQL; when asked whether similar database work was done before; or when investigating previous failures, object history, Oracle errors, run intent, outcomes, or log evidence.
---

# Database Engineering Memory

## Overview

Use this skill to answer: have we done something similar before, have we already tried this approach, what failed previously, what was the intended purpose, what happened, and which log contains the evidence.

The immutable source of truth is the project log tree under `logs/<env>/runs`. The SQLite database at `.codex/db-history.sqlite` is only a query surface and may be rebuilt from logs at any time.

## Required Workflow

1. Locate the project root and confirm `bin/run-sql.sh` exists.
2. If `.codex/db-history.sqlite` is missing or stale, run `bin/db-history-init.sh --rebuild`.
3. Search history before database work:
   - Search by task description with `bin/db-history-similar.sh "<task description>"`.
   - Search by object or script name with `bin/db-history-script.sh <term>`.
   - Search previous failures or Oracle errors with `bin/db-history-failures.sh <term>`.
   - Search a commit with `bin/db-history-commit.sh <commit-prefix>` when relevant.
4. Inspect a matching run with `bin/db-history-show.sh <run_id>`. Open the referenced log file only when details beyond the SQLite record are needed.
5. Add an `INTENT` block to every SQL script that will be executed.
6. Execute SQL only through `bin/run-sql.sh --env <dev|test|prod> --script <file.sql> [--log-level normal|debug]`.
7. Review the outcome, `USER_ERRORS` output, SQLite record, and log file path.
8. Do not repeat a previously failed approach unless the new attempt explains why it differs.

## Query Scripts

- `bin/db-history-recent.sh [env] [limit]`: show recent runs.
- `bin/db-history-failures.sh [term]`: show recent failures, optionally filtered.
- `bin/db-history-script.sh <term>`: find runs by script, path, intent, or summary.
- `bin/db-history-commit.sh <commit-prefix>`: find runs linked to a git commit.
- `bin/db-history-similar.sh "<description>"`: search intent, summary, script, and path. Uses FTS5 when available and falls back to `LIKE`.
- `bin/db-history-show.sh <run_id>`: display the full SQLite record and log path without dumping the log.

## Intent Block

Place this near the top of SQL scripts before execution:

```sql
-- INTENT:
-- Purpose: Add customer preference storage.
-- Approach: Create CUSTOMER_PREFS rather than extending CUSTOMER.
-- Reason: Preferences evolve independently.
-- Expected objects:
--   CUSTOMER_PREFS
--   CUSTOMER_PREFS_PK
-- Risk: Low
-- Prior history checked: None found.
-- END INTENT
```

## Guardrails

- Treat the log file as authoritative whenever SQLite and the log disagree.
- Keep the solution simple: no vector database, embeddings, knowledge graph, rollback generator, dependency analyser, schema reconstruction, object lineage tracker, or multi-agent orchestration.
- Production execution requires `ALLOW_PROD_SQL=yes`.
- If query results are empty but logs exist, run `bin/db-history-init.sh --rebuild` before concluding there is no history.
