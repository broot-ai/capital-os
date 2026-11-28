#!/usr/bin/env bash
# Тест SQL-миграций на временной базе PostgreSQL (не на Supabase).
# Использование: PGHOST=... PGPORT=... PGUSER=postgres scripts/test-sql.sh
set -euo pipefail
DB="capital_test_$$"
createdb "$DB"
trap 'dropdb --if-exists "$DB"' EXIT
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f supabase/tests/00_auth_shim.sql
for m in supabase/migrations/*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$m"; done
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f supabase/tests/10_capital_core_test.sql 2>&1 | sed 's/^psql:[^ ]* NOTICE:  //'
echo "SQL: все проверки пройдены"
