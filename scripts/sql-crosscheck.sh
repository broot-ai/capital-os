#!/usr/bin/env bash
set -euo pipefail
DB="capital_xcheck_$$"
createdb "$DB"; trap 'dropdb --if-exists "$DB"' EXIT
psql -q -d "$DB" -f supabase/tests/00_auth_shim.sql >/dev/null 2>&1
for m in supabase/migrations/*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$m" >/dev/null 2>&1; done
${TSX:-npx tsx} scripts/sql-crosscheck.ts /tmp/capital-crosscheck.sql
OUT=$(psql -q -At -d "$DB" -f /tmp/capital-crosscheck.sql | grep -E "^(client|MISMATCH)")
echo "$OUT"
if echo "$OUT" | grep -q MISMATCH; then echo "Расхождение клиент/сервер"; exit 1; fi
